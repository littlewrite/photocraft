//! The neutral camera state behind the mobile `camera.*` commands.
//!
//! The transport layer knows PTP; this layer knows what the page shows. It maps
//! the body's Sony properties to shutter/aperture/ISO/EV/white balance, writes
//! the same property the page read, and waits for the body to confirm a write
//! before reporting it (P-066). The host still owns discovery and sockets.

use std::time::Duration;

use crate::ptp::{encode_property_value, parse_property_value, CapturedImage, DeviceInfo, PropertyDescriptor, PtpValue};
use crate::ptpip::{Error, LinkFactory, PtpIpSession, Result, GET_OBJECT, OK};
use crate::sony::{
    HandshakeOptions, HandshakeReport, APERTURE_PROPERTY, ASPECT_RATIO_PROPERTY, CAPTURED_IMAGE_HANDLE, EXPOSURE_COMPENSATION_PROPERTY, HOST_AND_CARD_STORE_DESTINATION, ISO_PROPERTY,
    ISO_STANDARD_PROPERTY, LAST_CAPTURED_HANDLE_PROPERTY, SHUTTER_PROPERTY, SHUTTER_STANDARD_PROPERTY, STORAGE_DESTINATION_PROPERTY, WHITE_BALANCE_PROPERTY,
};

const READBACK_ATTEMPTS: usize = 12;
const READBACK_DELAY: Duration = Duration::from_millis(250);

#[derive(Clone, Debug)]
pub struct CameraOptions {
    pub name: String,
    pub guid: [u8; 16],
    pub handshake: HandshakeOptions,
    pub readback_attempts: usize,
    pub readback_delay: Duration,
    pub focus_hold: Duration,
    pub capture_wake: Duration,
    pub capture_after_full: Duration,
    /// How long to wait for `0xD215` to name a new object after the shutter.
    pub capture_timeout: Duration,
}

impl Default for CameraOptions {
    fn default() -> Self {
        Self {
            name: "PhotoCraft mobile".into(),
            guid: *b"photocraft-mobil",
            handshake: HandshakeOptions::default(),
            readback_attempts: READBACK_ATTEMPTS,
            readback_delay: READBACK_DELAY,
            focus_hold: Duration::from_millis(600),
            capture_wake: Duration::from_millis(400),
            capture_after_full: Duration::from_millis(600),
            capture_timeout: Duration::from_secs(15),
        }
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct CameraValues {
    /// Normalized position in the body's shutter choices.
    pub shutter: f64,
    /// Normalized position in the body's aperture choices.
    pub aperture: f64,
    /// Normalized position in the body's ISO choices.
    pub iso: f64,
    /// Exposure compensation in EV, not a normalized position.
    pub ev: f64,
    /// Normalized position in the body's white-balance choices.
    pub wb: f64,
    /// Normalized position in the body's aspect-ratio choices.
    pub aspect: f64,
}

#[derive(Clone, Debug, PartialEq)]
pub struct CameraSnapshot {
    pub connected: bool,
    pub simulated: bool,
    pub model: String,
    pub manufacturer: String,
    pub serial: String,
    pub property_count: usize,
    pub shutter: String,
    pub aperture: String,
    pub iso: String,
    pub ev: String,
    pub wb: String,
    pub aspect: String,
    pub focus: String,
    pub shots: u32,
    pub values: CameraValues,
}

/// One open Sony session with the body's current property descriptions. The
/// session is not `Send`: the ABI keeps it on the owner thread, matching the
/// existing thread-local camera state and the UI's command order.
pub struct TetherCamera {
    session: PtpIpSession,
    report: HandshakeReport,
    properties: Vec<PropertyDescriptor>,
    options: CameraOptions,
    focused: bool,
    shots: u32,
    /// The last `0xD215` object handle fetched, so a poll never returns the
    /// previous shot twice.
    last_captured: u32,
    last_name: Option<String>,
    /// Whether the page asked for a live-view stream. The worker owns the
    /// frame cadence; this only records what the UI last requested.
    live: bool,
}

impl TetherCamera {
    pub fn open(factory: &mut dyn LinkFactory, options: CameraOptions) -> Result<Self> {
        let mut session = PtpIpSession::connect(factory, &options.name, &options.guid)
            .map_err(|error| Error::Protocol(format!("init: {error}")))?;
        let report = session.sony_handshake(options.handshake).map_err(|error| Error::Protocol(format!("handshake: {error}")))?;
        let properties = session.get_all_properties().map_err(|error| Error::Protocol(format!("properties: {error}")))?;
        let mut camera = Self::from_ready_session(session, report, properties, options);
        // Best effort: a body that does not describe 0xD222 can still stream
        // live view; only the capture fetch depends on the host store.
        let _ = camera.enable_host_store();
        Ok(camera)
    }

    /// A ready session is accepted separately so a USB or Network.framework
    /// adapter can perform its own init and still share the page mapping.
    pub fn from_ready_session(session: PtpIpSession, report: HandshakeReport, properties: Vec<PropertyDescriptor>, options: CameraOptions) -> Self {
        let last_captured = properties
            .iter()
            .find(|descriptor| descriptor.code == LAST_CAPTURED_HANDLE_PROPERTY)
            .and_then(|descriptor| descriptor.current_value.number())
            .filter(|value| *value > 0.0)
            .map(|value| value as u32)
            .unwrap_or(0);
        Self { session, report, properties, options, focused: false, shots: 0, last_captured, last_name: None, live: false }
    }

    pub fn device(&self) -> &DeviceInfo {
        &self.report.device
    }

    pub fn property_count(&self) -> usize {
        self.properties.len()
    }

    pub fn refresh(&mut self) -> Result<()> {
        self.properties = self.session.get_all_properties()?;
        Ok(())
    }

    pub fn snapshot(&self) -> CameraSnapshot {
        let shutter = self.shutter_seconds();
        let aperture = self.current_number(APERTURE_PROPERTY).map(|raw| raw / 100.0);
        let iso = self.iso_value();
        let ev = self.current_signed(EXPOSURE_COMPENSATION_PROPERTY).map(|milli| milli as f64 / 1000.0);
        let wb = self.current_number(WHITE_BALANCE_PROPERTY).map(|raw| raw as u16);
        let aspect = self.current_number(ASPECT_RATIO_PROPERTY).map(|raw| raw as u16);

        CameraSnapshot {
            connected: true,
            simulated: false,
            model: self.report.device.model.clone(),
            manufacturer: self.report.device.manufacturer.clone(),
            serial: self.report.device.serial.clone(),
            property_count: self.properties.len(),
            shutter: shutter.map(shutter_label).unwrap_or_else(|| "—".into()),
            aperture: aperture.map(|value| format!("f/{}", trim_number(value, 1))).unwrap_or_else(|| "—".into()),
            iso: iso.map(iso_label).unwrap_or_else(|| "—".into()),
            ev: ev.map(|value| format!("{value:+.1}")).unwrap_or_else(|| "—".into()),
            wb: wb.map(white_balance_label).unwrap_or_else(|| "—".into()),
            aspect: aspect.map(aspect_ratio_label).unwrap_or_else(|| "—".into()),
            focus: if self.focused { "AF-S 已合焦".into() } else { "AF-S".into() },
            shots: self.shots,
            values: CameraValues {
                shutter: self.normalized(Self::shutter_code(&self.properties)),
                aperture: self.normalized(Some(APERTURE_PROPERTY)),
                iso: self.normalized(Self::iso_code(&self.properties)),
                ev: ev.unwrap_or(0.0),
                wb: self.normalized(Some(WHITE_BALANCE_PROPERTY)),
                aspect: self.normalized(Some(ASPECT_RATIO_PROPERTY)),
            },
        }
    }

    /// Applies a page value. Shutter, aperture, ISO and white balance arrive as
    /// a 0–1 position; EV arrives in stops. The target is always an actual value
    /// from the body's descriptor, never a synthesized setting.
    pub fn set(&mut self, field: &str, value: f64) -> Result<()> {
        let code = match field {
            "shutter" => Self::shutter_code(&self.properties),
            "aperture" => Some(APERTURE_PROPERTY),
            "iso" => Self::iso_code(&self.properties),
            "ev" => Some(EXPOSURE_COMPENSATION_PROPERTY),
            "wb" => Some(WHITE_BALANCE_PROPERTY),
            "aspect" => Some(ASPECT_RATIO_PROPERTY),
            other => return Err(Error::Protocol(format!("unknown field {other}"))),
        }
        .ok_or_else(|| Error::Protocol(format!("camera has no {field} property")))?;
        let index = self
            .properties
            .iter()
            .position(|descriptor| descriptor.code == code)
            .ok_or_else(|| Error::Protocol(format!("camera did not describe property 0x{code:04X}")))?;
        if !self.properties[index].can_set() {
            return Err(Error::Protocol(format!("property 0x{code:04X} is read-only")));
        }
        let target = target_value(&self.properties[index], field, value)?;
        let data = encode_property_value(&target, self.properties[index].data_type)?;
        self.session.set_property_value(code, &data)?;

        let mut last = target.clone();
        for attempt in 0..self.options.readback_attempts {
            if attempt > 0 && !self.options.readback_delay.is_zero() {
                std::thread::sleep(self.options.readback_delay);
            }
            let raw = self.session.get_property_value(code)?;
            last = parse_property_value(&raw, self.properties[index].data_type)?;
            if last == target {
                self.properties[index].current_value = last;
                return Ok(());
            }
        }
        self.properties[index].current_value = last.clone();
        Err(Error::Protocol(format!("property 0x{code:04X} did not confirm {target:?} (body reads {last:?})")))
    }

    /// One live-view JPEG. Sony answers `0xFFFFC002` with an offset/length
    /// package, not the JPEG alone; `jpeg_from_live_view` extracts the frame
    /// and trims it to the end marker. The caller owns the cadence.
    pub fn live_view_frame(&mut self) -> Result<Vec<u8>> {
        let package = self.session.live_view_frame()?;
        crate::ptp::jpeg_from_live_view(&package).ok_or_else(|| Error::Protocol("live view package has no JPEG".into()))
    }

    pub fn set_live_view(&mut self, on: bool) {
        self.live = on;
    }

    pub fn live_viewing(&self) -> bool {
        self.live
    }

    pub fn focus(&mut self) -> Result<()> {
        self.session.focus_with_delay(self.options.focus_hold)?;
        self.focused = true;
        Ok(())
    }

    /// The shutter sequence S1 → S2 → release. Fetching the resulting object is
    /// a separate call: the body publishes its handle after the press returns.
    pub fn capture(&mut self) -> Result<()> {
        // RAM keeps the previous shot, and the body then reports it as the
        // newest image the moment a new capture starts. Discard it first, the
        // same way the Android USB probe does (P-121).
        self.clear_ram_image();
        self.session.capture_with_delays(self.options.capture_wake, self.options.capture_after_full)?;
        self.shots += 1;
        Ok(())
    }

    /// A body that keeps the shot for the host reports 0x8000–0x8FFF in
    /// `0xD215` while the package waits. Reading `0xFFFFC003` consumes it;
    /// below 0x8000 the body is back to a plain handle.
    fn clear_ram_image(&mut self) {
        // Fixtures that do not describe 0xD215 have no RAM slot to clear.
        if self.descriptor(LAST_CAPTURED_HANDLE_PROPERTY).is_none() {
            return;
        }
        for _ in 0..3 {
            let Ok(handle) = self.read_captured_handle() else { return };
            if !(0x8000..=0x8FFF).contains(&handle) {
                return;
            }
            let _ = self.session.send(GET_OBJECT, &[CAPTURED_IMAGE_HANDLE], None);
        }
    }

    /// Press the shutter, wait for the body to publish the shot through
    /// `0xD215`, then fetch it: the host package `0xFFFFC003` when the body
    /// reports the RAM range, otherwise the handle it names.
    pub fn capture_and_fetch(&mut self) -> Result<CapturedImage> {
        self.capture()?;
        self.fetch_last_capture()
    }

    /// Wait for a new `0xD215` handle and fetch it. Separate from `capture` so
    /// a caller can publish the shot count even when the transfer fails.
    pub fn fetch_last_capture(&mut self) -> Result<CapturedImage> {
        let handle = self.wait_for_capture()?;
        // A PC-tethered body reports 0x8001 in the RAM range until the host
        // reads the shot, and serves it as the host package 0xFFFFC003 — the
        // same object USB uses. Reading the value 0x8001 itself answers
        // 0x2009 (S35). A body that publishes a real handle keeps that path.
        let object = if (0x8000..=0x8FFF).contains(&handle) { CAPTURED_IMAGE_HANDLE } else { handle };
        let deadline = std::time::Instant::now() + self.options.capture_timeout;
        loop {
            match self.captured_object(object) {
                Ok(image) if Some(&image.name) != self.last_name.as_ref() => {
                    self.last_captured = handle;
                    self.last_name = Some(image.name.clone());
                    return Ok(image);
                }
                _ => {}
            }
            if std::time::Instant::now() >= deadline {
                return Err(Error::Protocol("body did not publish a new capture in time".into()));
            }
            std::thread::sleep(Duration::from_millis(300));
        }
    }

    fn wait_for_capture(&mut self) -> Result<u32> {
        let deadline = std::time::Instant::now() + self.options.capture_timeout;
        loop {
            let handle = self.read_captured_handle()?;
            // 0x8001 stays put between shots, so the package's filename is what
            // tells a new capture from the previous one (Compositor does the
            // same). Real handles still have to change.
            let ram = (0x8000..=0x8FFF).contains(&handle);
            if handle != 0 && (handle != self.last_captured || ram) {
                return Ok(handle);
            }
            if std::time::Instant::now() >= deadline {
                return Err(Error::Protocol("body did not publish a new capture in time".into()));
            }
            std::thread::sleep(Duration::from_millis(250));
        }
    }

    fn read_captured_handle(&mut self) -> Result<u32> {
        // The ZV-E10 does not answer `0x9204` on the Wi-Fi channel, so the
        // handle comes out of the property packet the page already reads
        // (P-121). `0x9204` stays as the fallback for bodies that do answer it.
        if self.descriptor(LAST_CAPTURED_HANDLE_PROPERTY).is_some() {
            if let Ok(descriptors) = self.session.get_all_properties() {
                if let Some(descriptor) = descriptors.iter().find(|descriptor| descriptor.code == LAST_CAPTURED_HANDLE_PROPERTY) {
                    return Ok(descriptor.current_value.number().filter(|number| *number > 0.0).map(|number| number as u32).unwrap_or(0));
                }
            }
        }
        let raw = self.session.get_property_value(LAST_CAPTURED_HANDLE_PROPERTY)?;
        let data_type = self.descriptor(LAST_CAPTURED_HANDLE_PROPERTY).map(|descriptor| descriptor.data_type);
        let value = match data_type {
            Some(data_type) => parse_property_value(&raw, data_type)?,
            None if raw.len() >= 4 => PtpValue::Unsigned(u32::from_le_bytes([raw[0], raw[1], raw[2], raw[3]]) as u64),
            None => return Err(Error::Protocol("0xD215 reply is shorter than a handle".into())),
        };
        Ok(value.number().filter(|number| *number > 0.0).map(|number| number as u32).unwrap_or(0))
    }

    fn captured_object(&mut self, handle: u32) -> Result<CapturedImage> {
        let (code, data) = self.session.send(GET_OBJECT, &[handle], None)?;
        if code != OK {
            return Err(Error::Protocol(format!("captured image GetObject answered 0x{code:04X}")));
        }
        CapturedImage::parse(&data)
    }

    /// A PC-tethered body writes the shot to the card only unless `0xD222`
    /// says host and card; without it every capture ends up with no host
    /// package to fetch. Read back with `0x9209`, never `0x9204`, which this
    /// body does not answer over PTP/IP (P-121).
    fn enable_host_store(&mut self) -> Result<()> {
        let Some(index) = self.properties.iter().position(|descriptor| descriptor.code == STORAGE_DESTINATION_PROPERTY) else {
            return Ok(());
        };
        if !self.properties[index].can_set() {
            return Ok(());
        }
        self.session.set_property_value(STORAGE_DESTINATION_PROPERTY, &HOST_AND_CARD_STORE_DESTINATION)?;
        if let Ok(descriptors) = self.session.get_all_properties() {
            self.properties = descriptors;
        }
        Ok(())
    }

    pub fn close(&mut self) {
        self.session.close();
    }

    /// The body's standard shutter property is only usable when it accepts a
    /// write; a ZV-E10 can describe `0x500D` read-only and expose the writable
    /// setting as Sony's `0xD20D`. Prefer the writable one, as Compositor's
    /// driver does, and fall back to the standard code for display-only lists.
    fn shutter_code(properties: &[PropertyDescriptor]) -> Option<u16> {
        let standard = properties.iter().find(|descriptor| descriptor.code == SHUTTER_STANDARD_PROPERTY);
        if standard.is_some_and(PropertyDescriptor::can_set) {
            return Some(SHUTTER_STANDARD_PROPERTY);
        }
        if properties.iter().any(|descriptor| descriptor.code == SHUTTER_PROPERTY) {
            return Some(SHUTTER_PROPERTY);
        }
        standard.map(|_| SHUTTER_STANDARD_PROPERTY)
    }

    fn iso_code(properties: &[PropertyDescriptor]) -> Option<u16> {
        if properties.iter().any(|descriptor| descriptor.code == ISO_PROPERTY) {
            Some(ISO_PROPERTY)
        } else if properties.iter().any(|descriptor| descriptor.code == ISO_STANDARD_PROPERTY) {
            Some(ISO_STANDARD_PROPERTY)
        } else {
            None
        }
    }

    fn descriptor(&self, code: u16) -> Option<&PropertyDescriptor> {
        self.properties.iter().find(|descriptor| descriptor.code == code)
    }

    fn current_number(&self, code: u16) -> Option<f64> {
        self.descriptor(code)?.current_value.number()
    }

    fn current_signed(&self, code: u16) -> Option<i64> {
        match self.descriptor(code)?.current_value {
            PtpValue::Signed(number) => Some(number),
            PtpValue::Unsigned(number) => i64::try_from(number).ok(),
            PtpValue::Text(_) | PtpValue::Array(_) => None,
        }
    }

    fn shutter_seconds(&self) -> Option<f64> {
        if let Some(value) = self.current_number(SHUTTER_STANDARD_PROPERTY).filter(|value| *value > 0.0) {
            return Some(value / 10_000.0);
        }
        let code = self.current_number(SHUTTER_PROPERTY)? as u32;
        let numerator = f64::from(code >> 16);
        let denominator = f64::from(code & 0xFFFF);
        (numerator > 0.0 && denominator > 0.0).then_some(numerator / denominator)
    }

    fn iso_value(&self) -> Option<f64> {
        if let Some(value) = self.current_number(ISO_STANDARD_PROPERTY).filter(|value| *value > 0.0) {
            return Some(value);
        }
        let code = self.current_number(ISO_PROPERTY)? as u32;
        (25..=409_600).contains(&code).then_some(f64::from(code))
    }

    fn normalized(&self, code: Option<u16>) -> f64 {
        let Some(descriptor) = code.and_then(|code| self.descriptor(code)) else { return 0.0 };
        let current = descriptor.current_value.number().unwrap_or(0.0);
        if let Some(values) = &descriptor.allowed_values {
            if values.len() > 1 {
                if let Some(index) = values.iter().position(|value| value == &descriptor.current_value) {
                    return index as f64 / (values.len() - 1) as f64;
                }
            }
        }
        if let Some(range) = &descriptor.range {
            let minimum = range.minimum.number().unwrap_or(0.0);
            let maximum = range.maximum.number().unwrap_or(minimum);
            if maximum > minimum {
                return ((current - minimum) / (maximum - minimum)).clamp(0.0, 1.0);
            }
        }
        0.0
    }
}

fn target_value(descriptor: &PropertyDescriptor, field: &str, value: f64) -> Result<PtpValue> {
    if field == "ev" {
        let raw = (value.clamp(-3.0, 3.0) * 1000.0).round();
        return choose_number(descriptor, raw);
    }
    let position = value.clamp(0.0, 1.0);
    if let Some(values) = &descriptor.allowed_values {
        if !values.is_empty() {
            let index = (position * (values.len() - 1) as f64).round() as usize;
            return Ok(values[index.min(values.len() - 1)].clone());
        }
    }
    if let Some(range) = &descriptor.range {
        let minimum = range.minimum.number().ok_or_else(|| Error::Protocol("range has no numeric minimum".into()))?;
        let maximum = range.maximum.number().ok_or_else(|| Error::Protocol("range has no numeric maximum".into()))?;
        let step = range.step.number().unwrap_or(1.0).abs().max(1.0);
        let raw = minimum + ((maximum - minimum) * position / step).round() * step;
        return choose_number(descriptor, raw);
    }
    Err(Error::Protocol(format!("property 0x{:04X} has no writable values", descriptor.code)))
}

fn choose_number(descriptor: &PropertyDescriptor, raw: f64) -> Result<PtpValue> {
    if let Some(values) = &descriptor.allowed_values {
        let mut best: Option<(f64, &PtpValue)> = None;
        for value in values {
            let Some(number) = value.number() else { continue };
            let distance = (number - raw).abs();
            if best.is_none_or(|(current, _)| distance < current) {
                best = Some((distance, value));
            }
        }
        return best.map(|(_, value)| value.clone()).ok_or_else(|| Error::Protocol("property has no numeric choices".into()));
    }
    match descriptor.default_value {
        PtpValue::Signed(_) => Ok(PtpValue::Signed(raw as i64)),
        PtpValue::Unsigned(_) => Ok(PtpValue::Unsigned(raw.max(0.0) as u64)),
        PtpValue::Text(_) | PtpValue::Array(_) => Err(Error::Protocol("property cannot take a number".into())),
    }
}

fn shutter_label(seconds: f64) -> String {
    if seconds >= 1.0 {
        format!("{} s", trim_number(seconds, 1))
    } else if seconds > 0.0 {
        format!("1/{}", (1.0 / seconds).round() as u64)
    } else {
        "—".into()
    }
}

fn iso_label(value: f64) -> String {
    if value >= 409_600.0 {
        "AUTO".into()
    } else {
        format!("{}", value.round() as u64)
    }
}

fn trim_number(value: f64, places: usize) -> String {
    let text = format!("{value:.places$}");
    text.trim_end_matches('0').trim_end_matches('.').to_string()
}

fn aspect_ratio_label(code: u16) -> String {
    match code {
        1 => "3:2",
        2 => "16:9",
        3 => "4:3",
        4 => "1:1",
        _ => "画幅",
    }
    .into()
}

fn white_balance_label(code: u16) -> String {
    match code {
        0x0002 => "AWB",
        0x0004 => "日光",
        0x8011 => "阴影",
        0x8010 => "阴天",
        0x0006 => "白炽灯",
        0x8001..=0x8004 => "荧光",
        0x0007 => "闪光",
        0x8012 => "5600K",
        _ => "白平衡",
    }
    .into()
}
