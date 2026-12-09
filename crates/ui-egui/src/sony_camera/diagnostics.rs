//! Protocol metadata only: never record pairing identities, device serials or image bytes.

use std::net::SocketAddr;
use std::time::{Duration, Instant};

use photocraft_tether::ptpip::{GET_OBJECT, INIT_COMMAND_ACK, INIT_FAIL, OPERATION_REQUEST, OPERATION_RESPONSE};
use photocraft_tether::{Link, LinkFactory, TcpLink};

pub(super) struct Factory {
    endpoint: SocketAddr,
    next_channel: usize,
}

impl Factory {
    pub(super) fn new(endpoint: SocketAddr) -> Self {
        Self { endpoint, next_channel: 0 }
    }
}

impl LinkFactory for Factory {
    fn connect(&mut self) -> photocraft_tether::ptpip::Result<Box<dyn Link>> {
        self.next_channel += 1;
        let channel = self.next_channel;
        let start = Instant::now();
        log::info!(target: "photocraft_camera", "channel {channel}: opening TCP");
        // The body can take over eight seconds to return its properties while
        // starting PC Remote. Keep that read budget separate from TCP connect.
        let stream = std::net::TcpStream::connect_timeout(&self.endpoint, Duration::from_secs(8)).inspect_err(|error| {
            log::warn!(target: "photocraft_camera", "channel {channel}: TCP connect failed after {} ms: {error}", start.elapsed().as_millis());
        })?;
        stream.set_read_timeout(Some(Duration::from_secs(20)))?;
        stream.set_write_timeout(Some(Duration::from_secs(8)))?;
        log::info!(target: "photocraft_camera", "channel {channel}: TCP ready in {} ms", start.elapsed().as_millis());
        Ok(Box::new(LoggedLink { inner: Box::new(TcpLink::new(stream)?), channel, pending: None }))
    }
}

struct LoggedLink {
    inner: Box<dyn Link>,
    channel: usize,
    pending: Option<(u16, u32, Instant)>,
}

impl Link for LoggedLink {
    fn write_packet(&mut self, kind: u32, payload: &[u8]) -> photocraft_tether::ptpip::Result<()> {
        if kind == OPERATION_REQUEST && payload.len() >= 10 {
            let opcode = u16::from_le_bytes([payload[4], payload[5]]);
            let transaction = u32::from_le_bytes([payload[6], payload[7], payload[8], payload[9]]);
            self.pending = Some((opcode, transaction, Instant::now()));
            if opcode != GET_OBJECT {
                log::info!(target: "photocraft_camera", "channel {}: request opcode=0x{opcode:04X} transaction={transaction}", self.channel);
            }
        }
        self.inner.write_packet(kind, payload)
    }

    fn read_packet(&mut self) -> photocraft_tether::ptpip::Result<(u32, Vec<u8>)> {
        let result = self.inner.read_packet();
        match &result {
            Ok((kind, payload)) if *kind == INIT_COMMAND_ACK || *kind == INIT_FAIL => {
                log::info!(target: "photocraft_camera", "channel {}: init packet=0x{kind:04X} bytes={}", self.channel, payload.len());
            }
            Ok((kind, payload)) if *kind == OPERATION_RESPONSE && payload.len() >= 6 => {
                let code = u16::from_le_bytes([payload[0], payload[1]]);
                let transaction = u32::from_le_bytes([payload[2], payload[3], payload[4], payload[5]]);
                if let Some((opcode, expected, start)) = self.pending
                    && transaction == expected
                {
                    if opcode != GET_OBJECT || code != photocraft_tether::ptpip::OK {
                        log::info!(target: "photocraft_camera", "channel {}: response opcode=0x{opcode:04X} transaction={transaction} code=0x{code:04X} elapsed_ms={}", self.channel, start.elapsed().as_millis());
                    }
                    self.pending = None;
                }
            }
            Err(error) => {
                if let Some((opcode, transaction, start)) = self.pending {
                    log::warn!(target: "photocraft_camera", "channel {}: opcode=0x{opcode:04X} transaction={transaction} failed after {} ms: {error}", self.channel, start.elapsed().as_millis());
                } else {
                    log::warn!(target: "photocraft_camera", "channel {}: read failed: {error}", self.channel);
                }
            }
            _ => {}
        }
        result
    }
}
