//! Recorded PTP/IP transcripts.
//!
//! A transcript is a line-oriented text file:
//!
//! ```text
//! pc-ptpip-replay 1
//! C control 0006 000000000100000001000000
//! S control 0007 012001000000
//! ```
//!
//! `C` is a client packet the session must write; `S` is a camera packet the
//! session reads. `control` and `events` name the two PTP/IP channels. Payloads
//! are lowercase hex without the 8-byte packet header, so a line stays readable
//! and a diff names the operation that changed.

use std::cell::{Cell, RefCell};
use std::collections::VecDeque;
use std::rc::Rc;

use crate::ptpip::{Error, Link, LinkFactory, Result};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Channel {
    Control,
    Events,
}

impl Channel {
    fn name(self) -> &'static str {
        match self {
            Self::Control => "control",
            Self::Events => "events",
        }
    }

    fn parse(text: &str) -> Option<Self> {
        match text {
            "control" => Some(Self::Control),
            "events" => Some(Self::Events),
            _ => None,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Direction {
    Client,
    Camera,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Entry {
    pub channel: Channel,
    pub direction: Direction,
    pub kind: u32,
    pub payload: Vec<u8>,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Transcript {
    pub entries: Vec<Entry>,
}

impl Transcript {
    pub fn push(&mut self, channel: Channel, direction: Direction, kind: u32, payload: &[u8]) {
        self.entries.push(Entry { channel, direction, kind, payload: payload.to_vec() });
    }

    pub fn to_text(&self) -> String {
        let mut text = String::from("pc-ptpip-replay 1\n");
        for entry in &self.entries {
            let direction = match entry.direction {
                Direction::Client => 'C',
                Direction::Camera => 'S',
            };
            text.push_str(&format!("{direction} {} {:04x} {}\n", entry.channel.name(), entry.kind, hex(&entry.payload)));
        }
        text
    }

    pub fn parse(text: &str) -> std::result::Result<Self, String> {
        let mut lines = text.lines();
        let header = lines.next().unwrap_or_default().trim();
        if header != "pc-ptpip-replay 1" {
            return Err(format!("expected `pc-ptpip-replay 1`, found `{header}`"));
        }
        let mut transcript = Self::default();
        for (index, line) in lines.enumerate() {
            let line = line.trim();
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            let mut fields = line.split_whitespace();
            let direction = match fields.next() {
                Some("C") => Direction::Client,
                Some("S") => Direction::Camera,
                other => return Err(format!("line {}: bad direction {other:?}", index + 2)),
            };
            let channel = fields.next().and_then(Channel::parse).ok_or_else(|| format!("line {}: bad channel", index + 2))?;
            let kind = fields.next().and_then(|field| u32::from_str_radix(field, 16).ok()).ok_or_else(|| format!("line {}: bad packet kind", index + 2))?;
            let payload = fields.next().map(unhex).transpose().map_err(|error| format!("line {}: {error}", index + 2))?.unwrap_or_default();
            transcript.entries.push(Entry { channel, direction, kind, payload });
        }
        Ok(transcript)
    }
}

/// Feeds one channel of a transcript. A recorded client packet must match what
/// the session writes byte for byte; a mismatch names the expected and actual
/// packets instead of letting the replay drift.
pub struct TranscriptLink {
    transcript: Rc<Transcript>,
    channel: Channel,
    cursor: Rc<Cell<usize>>,
}

impl TranscriptLink {
    pub fn new(transcript: Rc<Transcript>, channel: Channel) -> Self {
        Self { transcript, channel, cursor: Rc::new(Cell::new(0)) }
    }

    /// A handle that reports what is left after the link is moved into a
    /// session, so a test can prove the transcript was consumed exactly.
    pub fn probe(&self) -> TranscriptProbe {
        TranscriptProbe { transcript: Rc::clone(&self.transcript), channel: self.channel, cursor: Rc::clone(&self.cursor) }
    }

    fn next_entry(&mut self, direction: Direction) -> Result<Entry> {
        while self.cursor.get() < self.transcript.entries.len() {
            let index = self.cursor.get();
            let entry = &self.transcript.entries[index];
            self.cursor.set(index + 1);
            if entry.channel != self.channel {
                continue;
            }
            if entry.direction != direction {
                return Err(Error::Protocol(format!(
                    "{} channel expected {} packet, found {}",
                    self.channel.name(),
                    direction_name(direction),
                    direction_name(entry.direction)
                )));
            }
            return Ok(entry.clone());
        }
        Err(Error::Protocol(format!("{} channel ended while waiting for {}", self.channel.name(), direction_name(direction))))
    }
}

impl Link for TranscriptLink {
    fn write_packet(&mut self, kind: u32, payload: &[u8]) -> Result<()> {
        let expected = self.next_entry(Direction::Client)?;
        if expected.kind != kind || expected.payload != payload {
            return Err(Error::Protocol(format!(
                "{} write mismatch\nexpected {:04x} {}\nactual   {:04x} {}",
                self.channel.name(),
                expected.kind,
                hex(&expected.payload),
                kind,
                hex(payload)
            )));
        }
        Ok(())
    }

    fn read_packet(&mut self) -> Result<(u32, Vec<u8>)> {
        let entry = self.next_entry(Direction::Camera)?;
        Ok((entry.kind, entry.payload))
    }
}

pub struct TranscriptProbe {
    transcript: Rc<Transcript>,
    channel: Channel,
    cursor: Rc<Cell<usize>>,
}

impl TranscriptProbe {
    pub fn remaining(&self) -> usize {
        self.transcript.entries[self.cursor.get()..].iter().filter(|entry| entry.channel == self.channel).count()
    }
}

fn direction_name(direction: Direction) -> &'static str {
    match direction {
        Direction::Client => "client",
        Direction::Camera => "camera",
    }
}

/// A factory that hands out pre-built links: control first, then events.
pub struct ReplayFactory {
    links: VecDeque<Box<dyn Link>>,
}

impl ReplayFactory {
    pub fn new(links: Vec<Box<dyn Link>>) -> Self {
        Self { links: links.into() }
    }
}

impl LinkFactory for ReplayFactory {
    fn connect(&mut self) -> Result<Box<dyn Link>> {
        self.links.pop_front().ok_or_else(|| Error::Protocol("replay factory ran out of links".into()))
    }
}

/// Wraps a live link and records every whole packet in both directions. Pair it
/// with `TranscriptLink` to turn one real camera session into a replay test.
pub struct RecordingLink {
    inner: Box<dyn Link>,
    channel: Channel,
    entries: Rc<RefCell<Vec<Entry>>>,
}

impl RecordingLink {
    pub fn new(inner: Box<dyn Link>, channel: Channel, entries: Rc<RefCell<Vec<Entry>>>) -> Self {
        Self { inner, channel, entries }
    }
}

impl Link for RecordingLink {
    fn write_packet(&mut self, kind: u32, payload: &[u8]) -> Result<()> {
        self.entries.borrow_mut().push(Entry { channel: self.channel, direction: Direction::Client, kind, payload: payload.to_vec() });
        self.inner.write_packet(kind, payload)
    }

    fn read_packet(&mut self) -> Result<(u32, Vec<u8>)> {
        let (kind, payload) = self.inner.read_packet()?;
        self.entries.borrow_mut().push(Entry { channel: self.channel, direction: Direction::Camera, kind, payload: payload.clone() });
        Ok((kind, payload))
    }
}

fn hex(bytes: &[u8]) -> String {
    let mut text = String::with_capacity(bytes.len() * 2);
    for byte in bytes {
        text.push_str(&format!("{byte:02x}"));
    }
    text
}

fn unhex(text: &str) -> std::result::Result<Vec<u8>, String> {
    if !text.len().is_multiple_of(2) {
        return Err("hex payload has an odd length".into());
    }
    let mut bytes = Vec::with_capacity(text.len() / 2);
    for index in (0..text.len()).step_by(2) {
        let byte = u8::from_str_radix(&text[index..index + 2], 16).map_err(|_| format!("bad hex byte at {}", index / 2))?;
        bytes.push(byte);
    }
    Ok(bytes)
}
