//! Standard PTP payload parsers: device info, property descriptors, the
//! captured-image package and live-view JPEG extraction.
//!
//! The layouts mirror `Compositor/IO/PTPCatalog.swift` and
//! `Compositor/IO/SonyRemoteControl.swift`, which were verified against the
//! ZV-E10 over Wi-Fi and USB. This is a port of the read side, not a second
//! interpretation.

use crate::ptpip::Error;
use crate::ptpip::Result;

#[derive(Clone, Debug, PartialEq)]
pub enum PtpValue {
    Signed(i64),
    Unsigned(u64),
    Text(String),
    Array(Vec<PtpValue>),
}

impl PtpValue {
    pub fn number(&self) -> Option<f64> {
        match self {
            Self::Signed(value) => Some(*value as f64),
            Self::Unsigned(value) => Some(*value as f64),
            Self::Text(_) | Self::Array(_) => None,
        }
    }

    pub fn text(&self) -> Option<&str> {
        match self {
            Self::Text(value) => Some(value),
            _ => None,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DeviceInfo {
    pub manufacturer: String,
    pub model: String,
    pub version: String,
    pub serial: String,
}

impl DeviceInfo {
    /// Standard PTP DeviceInfo: version fields, vendor string, functional mode,
    /// five value lists, then manufacturer/model/version/serial.
    pub fn parse(data: &[u8]) -> Result<Self> {
        let mut cursor = Cursor::new(data);
        cursor.skip(8)?;
        let _vendor_extension = read_ptp_string(&mut cursor)?;
        cursor.u16()?;
        for _ in 0..5 {
            let count = cursor.u32()? as usize;
            cursor.skip(count.checked_mul(2).ok_or_else(|| Error::Protocol("oversized PTP list".into()))?)?;
        }
        let manufacturer = read_ptp_string(&mut cursor)?;
        let model = read_ptp_string(&mut cursor)?;
        let version = read_ptp_string(&mut cursor)?;
        let serial = read_ptp_string(&mut cursor).unwrap_or_default();
        Ok(Self { manufacturer, model, version, serial })
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ExtendedDeviceInfo {
    pub protocol_version: u16,
    pub property_codes: Vec<u16>,
    pub control_codes: Vec<u16>,
}

impl ExtendedDeviceInfo {
    pub fn parse(data: &[u8]) -> Result<Self> {
        let mut cursor = Cursor::new(data);
        let protocol_version = cursor.u16()?;
        let property_codes = cursor.u16_array()?;
        let control_codes = cursor.u16_array()?;
        if cursor.remaining() != 0 {
            return Err(Error::Protocol(format!("extended device info has {} trailing bytes", cursor.remaining())));
        }
        Ok(Self { protocol_version, property_codes, control_codes })
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct PropertyRange {
    pub minimum: PtpValue,
    pub maximum: PtpValue,
    pub step: PtpValue,
}

#[derive(Clone, Debug, PartialEq)]
pub struct PropertyDescriptor {
    pub code: u16,
    pub data_type: u16,
    pub get_set: u8,
    pub enabled: u8,
    pub default_value: PtpValue,
    pub current_value: PtpValue,
    pub form: u8,
    pub range: Option<PropertyRange>,
    pub allowed_values: Option<Vec<PtpValue>>,
}

impl PropertyDescriptor {
    /// The body marks a writable property's enabled byte 1 or 2; only 0 disables it.
    pub fn can_set(&self) -> bool {
        self.get_set != 0 && self.enabled != 0
    }
}

/// `GetAllDevicePropertyInfo` (`0x9209`) carries an 8-byte Sony header, then
/// back-to-back descriptors. Each descriptor ends with a form flag and either a
/// range or two count-prefixed value lists.
pub fn parse_property_descriptors(data: &[u8]) -> Result<Vec<PropertyDescriptor>> {
    let mut cursor = Cursor::new(data);
    cursor.skip(8)?;
    let mut descriptors = Vec::new();
    while cursor.remaining() >= 6 {
        let code = cursor.u16()?;
        let data_type = cursor.u16()?;
        let get_set = cursor.u8()?;
        let enabled = cursor.u8()?;
        let default_value = read_value(&mut cursor, data_type)?;
        let current_value = read_value(&mut cursor, data_type)?;
        let form = cursor.u8()?;
        let mut range = None;
        let mut allowed_values = None;
        match form {
            0 => {}
            1 => {
                range = Some(PropertyRange {
                    minimum: read_value(&mut cursor, data_type)?,
                    maximum: read_value(&mut cursor, data_type)?,
                    step: read_value(&mut cursor, data_type)?,
                });
            }
            2 => {
                for list in 0..2 {
                    let count = cursor.u16()? as usize;
                    if count > 4096 {
                        return Err(Error::Protocol(format!("property 0x{code:04X} lists {count} values")));
                    }
                    let mut values = Vec::with_capacity(count);
                    for _ in 0..count {
                        values.push(read_value(&mut cursor, data_type)?);
                    }
                    if list == 0 {
                        allowed_values = Some(values);
                    }
                }
            }
            other => {
                return Err(Error::Protocol(format!("property 0x{code:04X} has form {other}")));
            }
        }
        descriptors.push(PropertyDescriptor { code, data_type, get_set, enabled, default_value, current_value, form, range, allowed_values });
    }
    Ok(descriptors)
}

/// The host-image package a PC-tethered body returns for `0xFFFFC003`: where the
/// file starts and how long it is, where its ObjectInfo starts, then the file
/// and that info.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CapturedImage {
    pub data: Vec<u8>,
    pub name: String,
    pub format_code: u16,
}

impl CapturedImage {
    pub fn parse(package: &[u8]) -> Result<Self> {
        let mut cursor = Cursor::new(package);
        let offset = cursor.u32()? as usize;
        let length = cursor.u32()? as usize;
        let info_offset = cursor.u32()? as usize;
        if length == 0 || offset > package.len() || length > package.len() - offset {
            return Err(Error::Protocol("captured image bounds are outside the package".into()));
        }
        let info = package.get(info_offset..).ok_or_else(|| Error::Protocol("ObjectInfo offset is outside the package".into()))?;
        if info.len() < 0x35 {
            return Err(Error::Protocol("ObjectInfo is shorter than its fixed part".into()));
        }
        let format_code = u16::from_le_bytes([info[4], info[5]]);
        let name_length = info[0x34] as usize;
        let name = if name_length > 0 {
            let end = 0x35usize
                .checked_add(name_length.checked_mul(2).ok_or_else(|| Error::Protocol("oversized file name".into()))?)
                .ok_or_else(|| Error::Protocol("oversized file name".into()))?;
            if end > info.len() {
                return Err(Error::Protocol("ObjectInfo file name runs past the package".into()));
            }
            let units: Vec<u16> = info[0x35..end].as_chunks::<2>().0.iter().map(|pair| u16::from_le_bytes(*pair)).collect();
            String::from_utf16_lossy(&units).replace('\0', "")
        } else {
            String::new()
        };
        Ok(Self { data: package[offset..offset + length].to_vec(), name: if name.is_empty() { "Captured".into() } else { name }, format_code })
    }
}

/// A live-view reply starts with the JPEG's offset and length; the body pads
/// past the end marker, so the last `FF D9` trims it.
pub fn jpeg_from_live_view(frame: &[u8]) -> Option<Vec<u8>> {
    if frame.len() < 8 {
        return None;
    }
    let offset = u32::from_le_bytes([frame[0], frame[1], frame[2], frame[3]]) as usize;
    let length = u32::from_le_bytes([frame[4], frame[5], frame[6], frame[7]]) as usize;
    if length <= 2 || offset > frame.len() || length > frame.len() - offset {
        return None;
    }
    let mut jpeg = frame[offset..offset + length].to_vec();
    if let Some(end) = jpeg.windows(2).rposition(|window| window == [0xFF, 0xD9]) {
        jpeg.truncate(end + 2);
    }
    if jpeg.is_empty() {
        None
    } else {
        Some(jpeg)
    }
}

/// Parses one property value with the type declared by its descriptor.
pub fn parse_property_value(data: &[u8], data_type: u16) -> Result<PtpValue> {
    let mut cursor = Cursor::new(data);
    let value = read_value(&mut cursor, data_type)?;
    if cursor.remaining() != 0 {
        return Err(Error::Protocol(format!("property value has {} trailing bytes", cursor.remaining())));
    }
    Ok(value)
}

/// Encodes a property value in the width the body declared. A string travels
/// as its own PTP string; a numeric value is little-endian.
pub fn encode_property_value(value: &PtpValue, data_type: u16) -> Result<Vec<u8>> {
    if data_type == 0xFFFF {
        let PtpValue::Text(text) = value else {
            return Err(Error::Protocol("a PTP string property needs a text value".into()));
        };
        let units: Vec<u16> = text.encode_utf16().collect();
        if units.len() >= 255 {
            return Err(Error::Protocol("PTP string is too long".into()));
        }
        let mut data = Vec::with_capacity(1 + (units.len() + 1) * 2);
        data.push(units.len() as u8 + 1);
        for unit in units {
            data.extend_from_slice(&unit.to_le_bytes());
        }
        data.extend_from_slice(&0u16.to_le_bytes());
        return Ok(data);
    }

    let number = match value {
        PtpValue::Signed(number) => *number,
        PtpValue::Unsigned(number) => *number as i64,
        PtpValue::Text(_) | PtpValue::Array(_) => {
            return Err(Error::Protocol(format!("data type 0x{data_type:04X} needs one number")));
        }
    };
    let width = match data_type {
        1 | 2 => 1,
        3 | 4 => 2,
        5 | 6 => 4,
        7 | 8 => 8,
        other => return Err(Error::Protocol(format!("unknown PTP data type 0x{other:04X}"))),
    };
    Ok(number.to_le_bytes()[..width].to_vec())
}

fn read_value(cursor: &mut Cursor<'_>, data_type: u16) -> Result<PtpValue> {
    if data_type == 0xFFFF {
        return Ok(PtpValue::Text(read_ptp_string(cursor)?));
    }
    if data_type & 0x4000 != 0 {
        let count = cursor.u32()? as usize;
        if count > 4096 {
            return Err(Error::Protocol(format!("array lists {count} values")));
        }
        let base = data_type & !0x4000;
        let mut values = Vec::with_capacity(count);
        for _ in 0..count {
            values.push(read_value(cursor, base)?);
        }
        return Ok(PtpValue::Array(values));
    }
    let (width, signed) = match data_type {
        1 => (1, true),
        2 => (1, false),
        3 => (2, true),
        4 => (2, false),
        5 => (4, true),
        6 => (4, false),
        7 => (8, true),
        8 => (8, false),
        other => return Err(Error::Protocol(format!("unknown PTP data type 0x{other:04X}"))),
    };
    let bytes = cursor.bytes(width)?;
    let unsigned = match width {
        1 => bytes[0] as u64,
        2 => u16::from_le_bytes([bytes[0], bytes[1]]) as u64,
        4 => u32::from_le_bytes([bytes[0], bytes[1], bytes[2], bytes[3]]) as u64,
        8 => u64::from_le_bytes([bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7]]),
        _ => unreachable!(),
    };
    if signed {
        let shift = 64 - width * 8;
        Ok(PtpValue::Signed(((unsigned << shift) as i64) >> shift))
    } else {
        Ok(PtpValue::Unsigned(unsigned))
    }
}

fn read_ptp_string(cursor: &mut Cursor<'_>) -> Result<String> {
    let count = cursor.u8()? as usize;
    if count == 0 {
        return Ok(String::new());
    }
    let bytes = cursor.bytes(count * 2)?;
    let units: Vec<u16> = bytes.as_chunks::<2>().0.iter().map(|pair| u16::from_le_bytes(*pair)).collect();
    Ok(String::from_utf16_lossy(&units).trim_end_matches('\0').to_string())
}

struct Cursor<'a> {
    data: &'a [u8],
    at: usize,
}

impl<'a> Cursor<'a> {
    fn new(data: &'a [u8]) -> Self {
        Self { data, at: 0 }
    }

    fn remaining(&self) -> usize {
        self.data.len().saturating_sub(self.at)
    }

    fn skip(&mut self, count: usize) -> Result<()> {
        if count > self.remaining() {
            return Err(Error::Protocol(format!("payload ends at {} while {count} more bytes were needed", self.data.len())));
        }
        self.at += count;
        Ok(())
    }

    fn bytes(&mut self, count: usize) -> Result<&'a [u8]> {
        if count > self.remaining() {
            return Err(Error::Protocol(format!("payload ends at {} while {count} more bytes were needed", self.data.len())));
        }
        let slice = &self.data[self.at..self.at + count];
        self.at += count;
        Ok(slice)
    }

    fn u8(&mut self) -> Result<u8> {
        Ok(self.bytes(1)?[0])
    }

    fn u16(&mut self) -> Result<u16> {
        let bytes = self.bytes(2)?;
        Ok(u16::from_le_bytes([bytes[0], bytes[1]]))
    }

    fn u32(&mut self) -> Result<u32> {
        let bytes = self.bytes(4)?;
        Ok(u32::from_le_bytes([bytes[0], bytes[1], bytes[2], bytes[3]]))
    }

    fn u16_array(&mut self) -> Result<Vec<u16>> {
        // PTP arrays store a 32-bit count even when each element is 16 bits.
        let count = self.u32()? as usize;
        if count > 4096 {
            return Err(Error::Protocol(format!("u16 array lists {count} values")));
        }
        let mut values = Vec::with_capacity(count);
        for _ in 0..count {
            values.push(self.u16()?);
        }
        Ok(values)
    }
}
