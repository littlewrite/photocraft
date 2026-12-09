//! PTP/IP packet framing and the transaction loop.
//!
//! A `Link` is one TCP connection that reads and writes whole PTP/IP packets.
//! Keeping the packet boundary here is the fix for P-065: a reader that consumes
//! the 8-byte header and then times out in the body shifts every later packet by
//! eight bytes.

use std::fmt;
use std::io;
use std::net::{TcpStream, ToSocketAddrs};
use std::time::Duration;

pub const INIT_COMMAND_REQUEST: u32 = 0x0001;
pub const INIT_COMMAND_ACK: u32 = 0x0002;
pub const INIT_EVENT_REQUEST: u32 = 0x0003;
pub const INIT_FAIL: u32 = 0x0005;
pub const OPERATION_REQUEST: u32 = 0x0006;
pub const OPERATION_RESPONSE: u32 = 0x0007;
pub const EVENT: u32 = 0x0008;
pub const START_DATA: u32 = 0x0009;
pub const DATA: u32 = 0x000A;
pub const END_DATA: u32 = 0x000C;

/// The largest packet accepted from a body. Live-view frames are well below it;
/// the bound stops a bad length from allocating unbounded memory.
const MAX_PACKET: usize = 64 * 1024 * 1024;

pub const OK: u16 = 0x2001;
pub const SESSION_NOT_OPEN: u16 = 0x2003;
pub const SESSION_ALREADY_OPEN: u16 = 0x2019;

pub const GET_DEVICE_INFO: u16 = 0x1001;
pub const OPEN_SESSION: u16 = 0x1002;
pub const CLOSE_SESSION: u16 = 0x1003;
pub const GET_OBJECT: u16 = 0x1009;
pub const SDIO_CONNECT: u16 = 0x9201;
pub const GET_EXTENDED_DEVICE_INFO: u16 = 0x9202;
pub const GET_DEVICE_PROPERTY_DESCRIPTION: u16 = 0x9203;
pub const GET_DEVICE_PROPERTY_VALUE: u16 = 0x9204;
pub const SET_DEVICE_PROPERTY_VALUE: u16 = 0x9205;
pub const CONTROL_DEVICE: u16 = 0x9207;
pub const GET_ALL_DEVICE_PROPERTY_INFO: u16 = 0x9209;

/// Operations whose reply carries a data phase. The phase byte is part of the
/// operation request; a body that is not told to expect data will not send it.
const DATA_IN_OPCODES: &[u16] =
    &[0x1001, 0x1004, 0x1007, 0x1008, 0x1009, 0x100A, 0x1014, 0x1015, 0x101B, 0x9201, 0x9202, 0x9203, 0x9204, 0x9206, 0x9209, 0x9211];

#[derive(Debug)]
pub enum Error {
    Io(io::Error),
    Timeout(String),
    Protocol(String),
    /// The Sony live-view object is not ready; the completed transaction can be polled again.
    LiveViewNotReady(u16),
}

impl fmt::Display for Error {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Io(error) => write!(formatter, "{error}"),
            Self::Timeout(message) => write!(formatter, "timeout: {message}"),
            Self::Protocol(message) => write!(formatter, "{message}"),
            Self::LiveViewNotReady(code) => write!(formatter, "live view is not ready (0x{code:04X})"),
        }
    }
}

impl std::error::Error for Error {
    fn source(&self) -> Option<&(dyn std::error::Error + 'static)> {
        match self {
            Self::Io(error) => Some(error),
            _ => None,
        }
    }
}

impl From<io::Error> for Error {
    fn from(error: io::Error) -> Self {
        match error.kind() {
            io::ErrorKind::TimedOut | io::ErrorKind::WouldBlock => Self::Timeout(error.to_string()),
            _ => Self::Io(error),
        }
    }
}

pub type Result<T> = std::result::Result<T, Error>;

/// One whole-packet PTP/IP connection. Implementations must never expose a
/// partial packet to the caller; partial bytes stay inside the adapter.
pub trait Link {
    fn write_packet(&mut self, kind: u32, payload: &[u8]) -> Result<()>;
    fn read_packet(&mut self) -> Result<(u32, Vec<u8>)>;
}

pub trait LinkFactory {
    fn connect(&mut self) -> Result<Box<dyn Link>>;
}

/// PTP/IP's six accepted initiator formats. `Standard` is tried first; a body
/// that predates the length-prefixed name answers a later form.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum InitFormat {
    Standard,
    NoVersion,
    LengthPrefixed,
    LengthPrefixedNoVersion,
    LengthPrefixedWith32BitLength,
    VersionOnly,
}

impl InitFormat {
    pub const ALL: [Self; 6] =
        [Self::Standard, Self::NoVersion, Self::LengthPrefixed, Self::LengthPrefixedNoVersion, Self::LengthPrefixedWith32BitLength, Self::VersionOnly];

    pub fn name(self) -> &'static str {
        match self {
            Self::Standard => "standard",
            Self::NoVersion => "noVersion",
            Self::LengthPrefixed => "lengthPrefixed",
            Self::LengthPrefixedNoVersion => "lengthPrefixedNoVersion",
            Self::LengthPrefixedWith32BitLength => "lengthPrefixedWith32BitLength",
            Self::VersionOnly => "versionOnly",
        }
    }
}

/// The initiator GUID is the body's client identity. A random GUID per run looks
/// like a new device and is refused while the old record exists (P-068), so the
/// caller persists and reuses this value.
pub fn init_payload(format: InitFormat, name: &str, guid: &[u8; 16]) -> Vec<u8> {
    let units: Vec<u16> = name.encode_utf16().collect();
    let mut payload = Vec::with_capacity(16 + units.len() * 2 + 16);
    payload.extend_from_slice(guid);
    let version = 0x0001_0000u32.to_le_bytes();
    match format {
        InitFormat::Standard => {
            push_utf16_z(&mut payload, &units);
            payload.extend_from_slice(&version);
        }
        InitFormat::NoVersion => {
            push_utf16_z(&mut payload, &units);
        }
        InitFormat::LengthPrefixed => {
            payload.push(units.len() as u8 + 1);
            push_utf16_z(&mut payload, &units);
            payload.extend_from_slice(&version);
        }
        InitFormat::LengthPrefixedNoVersion => {
            payload.push(units.len() as u8 + 1);
            push_utf16_z(&mut payload, &units);
        }
        InitFormat::LengthPrefixedWith32BitLength => {
            payload.extend_from_slice(&(units.len() as u32 + 1).to_le_bytes());
            push_utf16_z(&mut payload, &units);
            payload.extend_from_slice(&version);
        }
        InitFormat::VersionOnly => {
            payload.extend_from_slice(&version);
        }
    }
    payload
}

fn push_utf16_z(payload: &mut Vec<u8>, units: &[u16]) {
    for unit in units {
        payload.extend_from_slice(&unit.to_le_bytes());
    }
    payload.extend_from_slice(&0u16.to_le_bytes());
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Event {
    pub code: u16,
    pub transaction_id: u32,
    pub parameters: Vec<u32>,
}

impl Event {
    pub fn parse(payload: &[u8]) -> Option<Self> {
        if payload.len() < 6 || !(payload.len() - 6).is_multiple_of(4) {
            return None;
        }
        let code = u16::from_le_bytes([payload[0], payload[1]]);
        let transaction_id = u32::from_le_bytes([payload[2], payload[3], payload[4], payload[5]]);
        let parameters = payload[6..].as_chunks::<4>().0.iter().map(|chunk| u32::from_le_bytes(*chunk)).collect();
        Some(Self { code, transaction_id, parameters })
    }
}

/// A session owns the control connection and the event connection opened during
/// init. It does not own the socket type; the link does.
pub struct PtpIpSession {
    control: Box<dyn Link>,
    events: Option<Box<dyn Link>>,
    transaction: u32,
    sony_framing: bool,
    pub connection: u32,
    pub init_format: InitFormat,
    pub events_seen: Vec<Event>,
}

impl PtpIpSession {
    /// Runs the init handshake and opens the event channel. A fresh control
    /// connection is used for each init format, matching the probe and the
    /// body's behaviour after a refused format.
    pub fn connect(factory: &mut dyn LinkFactory, name: &str, guid: &[u8; 16]) -> Result<Self> {
        let mut last = String::from("no attempt");
        for format in InitFormat::ALL {
            let mut control = match factory.connect() {
                Ok(link) => link,
                Err(error) => {
                    last = error.to_string();
                    continue;
                }
            };
            if let Err(error) = control.write_packet(INIT_COMMAND_REQUEST, &init_payload(format, name, guid)) {
                last = error.to_string();
                continue;
            }
            let (kind, payload) = match control.read_packet() {
                Ok(packet) => packet,
                Err(error) => {
                    last = error.to_string();
                    continue;
                }
            };
            match kind {
                INIT_COMMAND_ACK if payload.len() >= 4 => {
                    let connection = u32::from_le_bytes([payload[0], payload[1], payload[2], payload[3]]);
                    let mut events = factory.connect().map_err(|error| Error::Protocol(format!("event connect: {error}")))?;
                    events.write_packet(INIT_EVENT_REQUEST, &connection.to_le_bytes()).map_err(|error| Error::Protocol(format!("event init: {error}")))?;
                    return Ok(Self {
                        control,
                        events: Some(events),
                        transaction: 1,
                        sony_framing: false,
                        connection,
                        init_format: format,
                        events_seen: Vec::new(),
                    });
                }
                INIT_COMMAND_ACK => last = format!("{} answered a short init ack", format.name()),
                INIT_FAIL => {
                    let reason = payload.get(0..4).map(|bytes| u32::from_le_bytes([bytes[0], bytes[1], bytes[2], bytes[3]])).unwrap_or(0);
                    last = format!("{} init refused 0x{reason:08X}", format.name());
                }
                other => last = format!("{} answered packet 0x{other:04X}", format.name()),
            }
        }
        Err(Error::Protocol(format!("no init format accepted ({last})")))
    }

    /// A low-level constructor for a host that owns init itself. Tests use it to
    /// exercise one transaction without replaying a whole handshake.
    #[doc(hidden)]
    pub fn from_links(control: Box<dyn Link>, events: Option<Box<dyn Link>>) -> Self {
        Self { control, events, transaction: 1, sony_framing: false, connection: 1, init_format: InitFormat::Standard, events_seen: Vec::new() }
    }

    pub fn next_transaction(&self) -> u32 {
        self.transaction
    }

    pub fn sony_framing(&self) -> bool {
        self.sony_framing
    }

    pub fn read_event(&mut self) -> Result<(u32, Vec<u8>)> {
        self.events.as_mut().ok_or_else(|| Error::Protocol("event channel is not open".into()))?.read_packet()
    }

    /// One PTP operation. `out_data` selects the data-out phase; the reply's
    /// data-in phase is assembled and returned with the response code.
    pub fn send(&mut self, opcode: u16, parameters: &[u32], out_data: Option<&[u8]>) -> Result<(u16, Vec<u8>)> {
        let transaction = self.transaction;
        self.transaction = self.transaction.wrapping_add(1).max(1);
        let phase = if out_data.is_some() {
            2u32
        } else if DATA_IN_OPCODES.contains(&opcode) {
            1u32
        } else {
            0u32
        };
        let mut payload = Vec::with_capacity(10 + parameters.len() * 4);
        payload.extend_from_slice(&phase.to_le_bytes());
        payload.extend_from_slice(&opcode.to_le_bytes());
        payload.extend_from_slice(&transaction.to_le_bytes());
        for parameter in parameters {
            payload.extend_from_slice(&parameter.to_le_bytes());
        }
        self.control.write_packet(OPERATION_REQUEST, &payload)?;

        if let Some(data) = out_data {
            let mut start = Vec::with_capacity(12);
            start.extend_from_slice(&transaction.to_le_bytes());
            start.extend_from_slice(&(data.len() as u64).to_le_bytes());
            self.control.write_packet(START_DATA, &start)?;
            if self.sony_framing {
                // A Sony body takes a write whole in EndData. The same bytes in
                // a Data packet leave its data phase open and it never answers.
                let mut body = Vec::with_capacity(4 + data.len());
                body.extend_from_slice(&transaction.to_le_bytes());
                body.extend_from_slice(data);
                self.control.write_packet(END_DATA, &body)?;
            } else {
                if !data.is_empty() {
                    self.control.write_packet(DATA, data)?;
                }
                self.control.write_packet(END_DATA, &[])?;
            }
        }

        self.read_response(transaction)
    }

    fn read_response(&mut self, transaction: u32) -> Result<(u16, Vec<u8>)> {
        let mut chunks: Vec<Vec<u8>> = Vec::new();
        let mut expected: Option<usize> = None;
        let mut owner = false;
        let mut assembled = Vec::new();
        loop {
            let (kind, payload) = self.control.read_packet()?;
            match kind {
                START_DATA => {
                    if payload.len() >= 12 {
                        let tid = u32::from_le_bytes([payload[0], payload[1], payload[2], payload[3]]);
                        let length = u64::from_le_bytes([payload[4], payload[5], payload[6], payload[7], payload[8], payload[9], payload[10], payload[11]]);
                        owner = tid == transaction;
                        if owner {
                            if length as usize > MAX_PACKET {
                                return Err(Error::Protocol(format!("data phase declares {length} bytes")));
                            }
                            chunks.clear();
                            expected = Some(length as usize);
                        }
                    }
                }
                DATA | END_DATA => {
                    if owner {
                        chunks.push(payload);
                        if kind == END_DATA {
                            assembled = assemble(&chunks, expected, &mut self.sony_framing);
                            chunks.clear();
                            owner = false;
                            expected = None;
                        }
                    }
                }
                OPERATION_RESPONSE => {
                    if payload.len() >= 6 {
                        let code = u16::from_le_bytes([payload[0], payload[1]]);
                        let tid = u32::from_le_bytes([payload[2], payload[3], payload[4], payload[5]]);
                        if tid == transaction {
                            return Ok((code, std::mem::take(&mut assembled)));
                        }
                    }
                }
                EVENT => {
                    if let Some(event) = Event::parse(&payload) {
                        self.events_seen.push(event);
                    }
                }
                _ => {}
            }
        }
    }

    /// Best-effort CloseSession. A body that already dropped the socket answers
    /// nothing; closing is not a reason to fail the caller.
    pub fn close(&mut self) {
        let _ = self.send(CLOSE_SESSION, &[], None);
    }
}

fn assemble(chunks: &[Vec<u8>], expected: Option<usize>, sony_framing: &mut bool) -> Vec<u8> {
    if chunks.is_empty() {
        return Vec::new();
    }
    let raw: usize = chunks.iter().map(Vec::len).sum();
    let detected = expected.is_some_and(|length| raw == length + 4 * chunks.len());
    if detected {
        *sony_framing = true;
    }
    if detected || *sony_framing {
        let mut data = Vec::with_capacity(raw.saturating_sub(4 * chunks.len()));
        for chunk in chunks {
            if chunk.len() >= 4 {
                data.extend_from_slice(&chunk[4..]);
            }
        }
        data
    } else {
        chunks.concat()
    }
}

/// The std TCP adapter. Every read keeps partial packet bytes in `buffer`, so a
/// short read resumes on the packet boundary instead of consuming a header.
pub struct TcpLink {
    stream: TcpStream,
    buffer: Vec<u8>,
}

impl TcpLink {
    pub fn new(stream: TcpStream) -> io::Result<Self> {
        stream.set_nodelay(true)?;
        Ok(Self { stream, buffer: Vec::new() })
    }

    pub fn connect(host: &str, port: u16, timeout: Duration) -> Result<Self> {
        let address = (host, port).to_socket_addrs()?.next().ok_or_else(|| Error::Protocol(format!("{host}:{port} did not resolve")))?;
        let stream = TcpStream::connect_timeout(&address, timeout)?;
        stream.set_read_timeout(Some(timeout))?;
        stream.set_write_timeout(Some(timeout))?;
        Self::new(stream).map_err(Error::Io)
    }
}

impl Link for TcpLink {
    fn write_packet(&mut self, kind: u32, payload: &[u8]) -> Result<()> {
        use std::io::Write;
        let length = 8usize.checked_add(payload.len()).ok_or_else(|| Error::Protocol("packet is too large".into()))?;
        let mut frame = Vec::with_capacity(length);
        frame.extend_from_slice(&(length as u32).to_le_bytes());
        frame.extend_from_slice(&kind.to_le_bytes());
        frame.extend_from_slice(payload);
        self.stream.write_all(&frame)?;
        Ok(())
    }

    fn read_packet(&mut self) -> Result<(u32, Vec<u8>)> {
        use std::io::Read;
        loop {
            if let Some(packet) = take_packet(&mut self.buffer)? {
                return Ok(packet);
            }
            let mut chunk = [0u8; 65_536];
            let read = self.stream.read(&mut chunk)?;
            if read == 0 {
                return Err(Error::Protocol("camera closed the connection".into()));
            }
            self.buffer.extend_from_slice(&chunk[..read]);
        }
    }
}

fn take_packet(buffer: &mut Vec<u8>) -> Result<Option<(u32, Vec<u8>)>> {
    if buffer.len() < 8 {
        return Ok(None);
    }
    let length = u32::from_le_bytes([buffer[0], buffer[1], buffer[2], buffer[3]]) as usize;
    if !(8..=MAX_PACKET).contains(&length) {
        return Err(Error::Protocol(format!("bad packet length {length}")));
    }
    if buffer.len() < length {
        return Ok(None);
    }
    let kind = u32::from_le_bytes([buffer[4], buffer[5], buffer[6], buffer[7]]);
    let payload = buffer[8..length].to_vec();
    buffer.drain(..length);
    Ok(Some((kind, payload)))
}

pub struct TcpLinkFactory {
    pub host: String,
    pub port: u16,
    pub timeout: Duration,
}

impl TcpLinkFactory {
    pub fn new(host: impl Into<String>, port: u16, timeout: Duration) -> Self {
        Self { host: host.into(), port, timeout }
    }
}

impl LinkFactory for TcpLinkFactory {
    fn connect(&mut self) -> Result<Box<dyn Link>> {
        Ok(Box::new(TcpLink::connect(&self.host, self.port, self.timeout)?))
    }
}
