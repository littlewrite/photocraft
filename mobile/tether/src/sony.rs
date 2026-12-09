//! Sony's PTP/IP handshake and the commands the mobile camera page needs.
//!
//! The sequence mirrors `tools/macos-ptpip-probe` and the iOS probe, which were
//! verified against a ZV-E10 on firmware 2.00: GetDeviceInfo, SDIO phase 1 with
//! an OpenSession fallback, phase 2, GetDeviceInfo again, GetExtendedDeviceInfo,
//! then phase 3. Property writes use `0x9205`; focus and the shutter use
//! `0x9207` ControlDevice.

use std::time::Duration;

use crate::ptp::{parse_property_descriptors, CapturedImage, DeviceInfo, ExtendedDeviceInfo, PropertyDescriptor};
use crate::ptpip::{
    Error, PtpIpSession, Result, CONTROL_DEVICE, GET_ALL_DEVICE_PROPERTY_INFO, GET_DEVICE_INFO, GET_DEVICE_PROPERTY_VALUE, GET_EXTENDED_DEVICE_INFO,
    GET_OBJECT, OK, OPEN_SESSION, SDIO_CONNECT, SESSION_ALREADY_OPEN, SESSION_NOT_OPEN, SET_DEVICE_PROPERTY_VALUE,
};

pub const LIVE_VIEW_HANDLE: u32 = 0xFFFF_C002;
pub const CAPTURED_IMAGE_HANDLE: u32 = 0xFFFF_C003;
/// The RAM slot a shot lands in when `0xD215` reports 0x8000 or above.
pub const RAM_IMAGE_HANDLE: u32 = 0xFFFF_C001;

pub const ISO_PROPERTY: u16 = 0xD21E;
pub const ISO_STANDARD_PROPERTY: u16 = 0x500F;
pub const SHUTTER_PROPERTY: u16 = 0xD20D;
pub const SHUTTER_STANDARD_PROPERTY: u16 = 0x500D;
pub const APERTURE_PROPERTY: u16 = 0x5007;
pub const WHITE_BALANCE_PROPERTY: u16 = 0x5005;
pub const ASPECT_RATIO_PROPERTY: u16 = 0xD211;
pub const EXPOSURE_COMPENSATION_PROPERTY: u16 = 0x5010;
pub const FILE_FORMAT_PROPERTY: u16 = 0xD269;
pub const LIVE_VIEW_QUALITY_PROPERTY: u16 = 0xD26A;
pub const LAST_CAPTURED_HANDLE_PROPERTY: u16 = 0xD215;
/// Where a shot is written: `0x0011` keeps the card copy and hands the file to
/// the host. Without the host bit a PC-tethered body never builds the
/// `0xFFFFC003` package, and the shutter only writes the card.
pub const STORAGE_DESTINATION_PROPERTY: u16 = 0xD222;
pub const HOST_AND_CARD_STORE_DESTINATION: [u8; 2] = [0x11, 0x00];

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ShutterControl {
    Half = 0xD2C1,
    Full = 0xD2C2,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct HandshakeReport {
    pub device: DeviceInfo,
    pub sdio: [u16; 3],
    pub opened_session: bool,
    pub extended: Option<ExtendedDeviceInfo>,
}

#[derive(Clone, Copy, Debug)]
pub struct HandshakeOptions {
    pub extended_attempts: usize,
    pub retry_delay: Duration,
}

impl Default for HandshakeOptions {
    fn default() -> Self {
        Self { extended_attempts: 2, retry_delay: Duration::from_millis(300) }
    }
}

impl PtpIpSession {
    /// Runs Sony's three-phase SDIO handshake and returns what the body said at
    /// each step. A body that answers `0x2003` to phase 1 has no open session, so
    /// the session is opened and phase 1 is repeated; this is the state
    /// ImageCaptureCore leaves behind on a reused connection.
    pub fn sony_handshake(&mut self, options: HandshakeOptions) -> Result<HandshakeReport> {
        let (code, data) = self.send(GET_DEVICE_INFO, &[], None).map_err(|error| Error::Protocol(format!("GetDeviceInfo: {error}")))?;
        if code != OK {
            return Err(Error::Protocol(format!("GetDeviceInfo answered 0x{code:04X}")));
        }
        let device = DeviceInfo::parse(&data)?;

        let (mut code, _) = self.send(SDIO_CONNECT, &[1, 0, 0], None).map_err(|error| Error::Protocol(format!("SDIO phase 1: {error}")))?;
        let mut opened_session = false;
        if code == SESSION_NOT_OPEN {
            let (opened, _) = self.send(OPEN_SESSION, &[1], None).map_err(|error| Error::Protocol(format!("OpenSession: {error}")))?;
            if opened != OK && opened != SESSION_ALREADY_OPEN {
                return Err(Error::Protocol(format!("OpenSession answered 0x{opened:04X}")));
            }
            opened_session = true;
            let (again, _) = self.send(SDIO_CONNECT, &[1, 0, 0], None).map_err(|error| Error::Protocol(format!("SDIO phase 1 retry: {error}")))?;
            code = again;
        }
        if code != OK {
            return Err(Error::Protocol(format!("SDIO phase 1 answered 0x{code:04X}")));
        }
        let sdio1 = code;

        let (sdio2, _) = self.send(SDIO_CONNECT, &[2, 0, 0], None).map_err(|error| Error::Protocol(format!("SDIO phase 2: {error}")))?;
        if sdio2 != OK {
            return Err(Error::Protocol(format!("SDIO phase 2 answered 0x{sdio2:04X}")));
        }
        // The probe re-reads device info between phases 2 and 3; the body uses
        // that window to finish starting its remote-control service.
        let (code, _) = self.send(GET_DEVICE_INFO, &[], None).map_err(|error| Error::Protocol(format!("GetDeviceInfo after phase 2: {error}")))?;
        if code != OK {
            return Err(Error::Protocol(format!("GetDeviceInfo after phase 2 answered 0x{code:04X}")));
        }

        let mut extended = None;
        let mut extended_error = String::from("no attempts configured");
        'formats: for modern in [true, false] {
            for _ in 0..options.extended_attempts {
                let parameters = if modern { vec![0x12C, 1] } else { vec![0x12C] };
                let (code, data) =
                    self.send(GET_EXTENDED_DEVICE_INFO, &parameters, None).map_err(|error| Error::Protocol(format!("GetExtendedDeviceInfo: {error}")))?;
                if code == OK {
                    match ExtendedDeviceInfo::parse(&data) {
                        Ok(info) => {
                            extended = Some(info);
                            break 'formats;
                        }
                        Err(error) => extended_error = error.to_string(),
                    }
                } else {
                    extended_error = format!("answered 0x{code:04X}");
                }
                if !options.retry_delay.is_zero() {
                    std::thread::sleep(options.retry_delay);
                }
            }
        }

        if extended.is_none() {
            return Err(Error::Protocol(format!("GetExtendedDeviceInfo: {extended_error}")));
        }

        let (sdio3, _) = self.send(SDIO_CONNECT, &[3, 0, 0], None).map_err(|error| Error::Protocol(format!("SDIO phase 3: {error}")))?;
        if sdio3 != OK {
            return Err(Error::Protocol(format!("SDIO phase 3 answered 0x{sdio3:04X}")));
        }
        Ok(HandshakeReport { device, sdio: [sdio1, sdio2, sdio3], opened_session, extended })
    }

    pub fn get_all_properties(&mut self) -> Result<Vec<PropertyDescriptor>> {
        let (code, data) = self.send(GET_ALL_DEVICE_PROPERTY_INFO, &[], None)?;
        if code != OK {
            return Err(Error::Protocol(format!("GetAllDevicePropertyInfo answered 0x{code:04X}")));
        }
        parse_property_descriptors(&data)
    }

    /// The raw property value. The descriptor's `data_type` names how to parse
    /// it; `ptp::parse_property_descriptors` gives that type in the same read.
    pub fn get_property_value(&mut self, code: u16) -> Result<Vec<u8>> {
        let (response, data) = self.send(GET_DEVICE_PROPERTY_VALUE, &[code as u32], None)?;
        if response != OK {
            return Err(Error::Protocol(format!("GetDevicePropertyValue 0x{code:04X} answered 0x{response:04X}")));
        }
        Ok(data)
    }

    /// A write, already encoded in the descriptor's data type. The body answers
    /// before it applies the value, so callers read back and poll (P-066).
    pub fn set_property_value(&mut self, code: u16, data: &[u8]) -> Result<()> {
        let (response, _) = self.send(SET_DEVICE_PROPERTY_VALUE, &[code as u32], Some(data))?;
        if response != OK {
            return Err(Error::Protocol(format!("SetDevicePropertyValue 0x{code:04X} answered 0x{response:04X}")));
        }
        Ok(())
    }

    /// Presses and releases one ControlDevice button. The two-byte data phase is
    /// `2` while held and `1` when released.
    pub fn press_shutter(&mut self, control: ShutterControl, pressed: bool) -> Result<()> {
        let (response, _) = self.send(CONTROL_DEVICE, &[control as u32], Some(&[if pressed { 2 } else { 1 }, 0]))?;
        if response != OK {
            return Err(Error::Protocol(format!("ControlDevice 0x{:04X} answered 0x{response:04X}", control as u16)));
        }
        Ok(())
    }

    /// S1 half press, hold, release. Sony's PTP exposes AF start rather than an
    /// arbitrary live-view coordinate.
    pub fn focus(&mut self) -> Result<()> {
        self.focus_with_delay(Duration::from_millis(600))
    }

    pub fn focus_with_delay(&mut self, hold: Duration) -> Result<()> {
        self.press_shutter(ShutterControl::Half, true)?;
        if !hold.is_zero() {
            std::thread::sleep(hold);
        }
        self.press_shutter(ShutterControl::Half, false)
    }

    /// The probe's capture sequence: a half press wakes the body and starts
    /// focus, the full press releases the shutter, then both are released. The
    /// host fetches the file after the body publishes it through `0xD215`.
    pub fn capture(&mut self) -> Result<()> {
        self.capture_with_delays(Duration::from_millis(400), Duration::from_millis(600))
    }

    pub fn capture_with_delays(&mut self, wake: Duration, after_full: Duration) -> Result<()> {
        let _ = self.press_shutter(ShutterControl::Half, true);
        if !wake.is_zero() {
            std::thread::sleep(wake);
        }
        self.press_shutter(ShutterControl::Full, true)?;
        if !after_full.is_zero() {
            std::thread::sleep(after_full);
        }
        let _ = self.press_shutter(ShutterControl::Full, false);
        let _ = self.press_shutter(ShutterControl::Half, false);
        Ok(())
    }

    /// One live-view frame. The reply is Sony's offset/length package rather
    /// than the JPEG alone; `ptp::jpeg_from_live_view` extracts the frame.
    pub fn live_view_frame(&mut self) -> Result<Vec<u8>> {
        let (code, data) = self.send(GET_OBJECT, &[LIVE_VIEW_HANDLE], None)?;
        // The live-view object can be absent or return a placeholder while
        // the body starts its preview. Only these completed replies are safe
        // to poll again; a transport timeout must not start another request.
        if matches!(code, 0x2009 | 0x200F) {
            return Err(Error::LiveViewNotReady(code));
        }
        if code != OK {
            return Err(Error::Protocol(format!("live view GetObject answered 0x{code:04X}")));
        }
        Ok(data)
    }

    /// The newest host image: a package holding the file and its ObjectInfo.
    pub fn last_captured_image(&mut self) -> Result<CapturedImage> {
        let (code, data) = self.send(GET_OBJECT, &[CAPTURED_IMAGE_HANDLE], None)?;
        if code != OK {
            return Err(Error::Protocol(format!("captured image GetObject answered 0x{code:04X}")));
        }
        CapturedImage::parse(&data)
    }
}
