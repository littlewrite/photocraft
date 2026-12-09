use std::io::Write;
use std::net::{TcpListener, TcpStream};
use std::rc::Rc;
use std::time::Duration;

use crate::camera::{CameraOptions, TetherCamera};
use crate::ptp::{jpeg_from_live_view, parse_property_descriptors, CapturedImage, DeviceInfo, ExtendedDeviceInfo, PtpValue};
use crate::ptpip::{
    init_payload, Event, InitFormat, Link, PtpIpSession, TcpLink, CONTROL_DEVICE, DATA, END_DATA, GET_ALL_DEVICE_PROPERTY_INFO, GET_DEVICE_INFO,
    GET_DEVICE_PROPERTY_VALUE, GET_EXTENDED_DEVICE_INFO, GET_OBJECT, INIT_COMMAND_ACK, INIT_COMMAND_REQUEST, INIT_EVENT_REQUEST, INIT_FAIL, OPEN_SESSION,
    OPERATION_REQUEST, OPERATION_RESPONSE, SDIO_CONNECT, SET_DEVICE_PROPERTY_VALUE, START_DATA,
};
use crate::sony::{HandshakeOptions, ShutterControl, LIVE_VIEW_HANDLE};
use crate::transcript::{Channel, Direction, ReplayFactory, Transcript, TranscriptLink};

const NAME: &str = "photocraft@phone";
const GUID: [u8; 16] = [0x11; 16];

fn ptp_string(text: &str) -> Vec<u8> {
    let units: Vec<u16> = text.encode_utf16().collect();
    let mut bytes = Vec::new();
    bytes.push(units.len() as u8 + 1);
    for unit in units {
        bytes.extend_from_slice(&unit.to_le_bytes());
    }
    bytes.extend_from_slice(&0u16.to_le_bytes());
    bytes
}

fn device_info() -> Vec<u8> {
    let mut bytes = Vec::new();
    bytes.extend_from_slice(&100u16.to_le_bytes());
    bytes.extend_from_slice(&0u32.to_le_bytes());
    bytes.extend_from_slice(&100u16.to_le_bytes());
    bytes.extend_from_slice(&ptp_string(""));
    bytes.extend_from_slice(&0u16.to_le_bytes());
    for _ in 0..5 {
        bytes.extend_from_slice(&0u32.to_le_bytes());
    }
    bytes.extend_from_slice(&ptp_string("Sony Corporation"));
    bytes.extend_from_slice(&ptp_string("ZV-E10"));
    bytes.extend_from_slice(&ptp_string("2.00"));
    bytes.extend_from_slice(&ptp_string("1234567"));
    bytes
}

fn extended_info() -> Vec<u8> {
    let mut bytes = Vec::new();
    bytes.extend_from_slice(&1u16.to_le_bytes());
    bytes.extend_from_slice(&2u32.to_le_bytes());
    bytes.extend_from_slice(&0x5007u16.to_le_bytes());
    bytes.extend_from_slice(&0xD21Eu16.to_le_bytes());
    bytes.extend_from_slice(&1u32.to_le_bytes());
    bytes.extend_from_slice(&0xD2C1u16.to_le_bytes());
    bytes
}

fn operation_request(phase: u32, opcode: u16, transaction: u32, parameters: &[u32]) -> Vec<u8> {
    let mut payload = Vec::new();
    payload.extend_from_slice(&phase.to_le_bytes());
    payload.extend_from_slice(&opcode.to_le_bytes());
    payload.extend_from_slice(&transaction.to_le_bytes());
    for parameter in parameters {
        payload.extend_from_slice(&parameter.to_le_bytes());
    }
    payload
}

fn operation_response(code: u16, transaction: u32) -> Vec<u8> {
    let mut payload = Vec::new();
    payload.extend_from_slice(&code.to_le_bytes());
    payload.extend_from_slice(&transaction.to_le_bytes());
    payload
}

fn start_data(transaction: u32, length: usize) -> Vec<u8> {
    let mut payload = Vec::new();
    payload.extend_from_slice(&transaction.to_le_bytes());
    payload.extend_from_slice(&(length as u64).to_le_bytes());
    payload
}

fn sony_data(transaction: u32, data: &[u8]) -> Vec<u8> {
    let mut payload = transaction.to_le_bytes().to_vec();
    payload.extend_from_slice(data);
    payload
}

fn append_descriptor(data: &mut Vec<u8>, code: u16, data_type: u16, default: &[u8], current: &[u8], form: u8, tail: &[u8]) {
    data.extend_from_slice(&code.to_le_bytes());
    data.extend_from_slice(&data_type.to_le_bytes());
    data.push(1);
    data.push(1);
    data.extend_from_slice(default);
    data.extend_from_slice(current);
    data.push(form);
    data.extend_from_slice(tail);
}

fn allowed_tail(data_type: u16, values: &[i64]) -> Vec<u8> {
    let mut tail = Vec::new();
    tail.extend_from_slice(&(values.len() as u16).to_le_bytes());
    for value in values {
        match data_type {
            4 => tail.extend_from_slice(&(*value as u16).to_le_bytes()),
            6 => tail.extend_from_slice(&(*value as u32).to_le_bytes()),
            5 => tail.extend_from_slice(&(*value as i32).to_le_bytes()),
            _ => unimplemented!(),
        }
    }
    tail.extend_from_slice(&(values.len() as u16).to_le_bytes());
    for value in values {
        match data_type {
            4 => tail.extend_from_slice(&(*value as u16).to_le_bytes()),
            6 => tail.extend_from_slice(&(*value as u32).to_le_bytes()),
            5 => tail.extend_from_slice(&(*value as i32).to_le_bytes()),
            _ => unimplemented!(),
        }
    }
    tail
}

/// A compact but real-shaped property list: normalized choices for every dial
/// band, a signed EV list and the white-balance codes the page names.
fn property_info(iso_current: u32, wb_current: u16) -> Vec<u8> {
    let mut data = vec![0u8; 8];
    let shutter: Vec<i64> = vec![10, 20, 40, 80, 160, 320, 640, 1250, 2500, 5000, 10000];
    append_descriptor(&mut data, 0x500D, 6, &1250u32.to_le_bytes(), &1250u32.to_le_bytes(), 2, &allowed_tail(6, &shutter));
    let aperture: Vec<i64> = vec![140, 200, 280, 400, 560, 800, 1100, 1600, 2200];
    append_descriptor(&mut data, 0x5007, 4, &400u16.to_le_bytes(), &400u16.to_le_bytes(), 2, &allowed_tail(4, &aperture));
    let iso: Vec<i64> = vec![100, 200, 400, 800, 1600, 3200, 6400, 12800];
    append_descriptor(&mut data, 0xD21E, 6, &800u32.to_le_bytes(), &iso_current.to_le_bytes(), 2, &allowed_tail(6, &iso));
    let ev: Vec<i64> = vec![-3000, -2000, -1000, 0, 1000, 2000, 3000];
    append_descriptor(&mut data, 0x5010, 5, &0i32.to_le_bytes(), &0i32.to_le_bytes(), 2, &allowed_tail(5, &ev));
    let wb: Vec<i64> = vec![2, 4, 0x8010, 6, 0x8001, 0x8012];
    append_descriptor(&mut data, 0x5005, 4, &2u16.to_le_bytes(), &wb_current.to_le_bytes(), 2, &allowed_tail(4, &wb));
    let aspect: Vec<i64> = vec![1, 2, 3, 4];
    append_descriptor(&mut data, 0xD211, 4, &3u16.to_le_bytes(), &3u16.to_le_bytes(), 2, &allowed_tail(4, &aspect));
    data
}

fn push_property_read(transcript: &mut Transcript, transaction: u32, data: &[u8]) {
    let control = Channel::Control;
    transcript.push(control, Direction::Client, OPERATION_REQUEST, &operation_request(1, GET_ALL_DEVICE_PROPERTY_INFO, transaction, &[]));
    transcript.push(control, Direction::Camera, START_DATA, &start_data(transaction, data.len()));
    transcript.push(control, Direction::Camera, END_DATA, &sony_data(transaction, data));
    transcript.push(control, Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, transaction));
}

fn push_property_value(transcript: &mut Transcript, transaction: u32, code: u16, data: &[u8]) {
    let control = Channel::Control;
    transcript.push(control, Direction::Client, OPERATION_REQUEST, &operation_request(1, GET_DEVICE_PROPERTY_VALUE, transaction, &[code as u32]));
    transcript.push(control, Direction::Camera, START_DATA, &start_data(transaction, data.len()));
    transcript.push(control, Direction::Camera, END_DATA, &sony_data(transaction, data));
    transcript.push(control, Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, transaction));
}

fn push_property_write(transcript: &mut Transcript, transaction: u32, code: u16, data: &[u8]) {
    let control = Channel::Control;
    transcript.push(control, Direction::Client, OPERATION_REQUEST, &operation_request(2, SET_DEVICE_PROPERTY_VALUE, transaction, &[code as u32]));
    transcript.push(control, Direction::Client, START_DATA, &start_data(transaction, data.len()));
    transcript.push(control, Direction::Client, END_DATA, &sony_data(transaction, data));
    transcript.push(control, Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, transaction));
}

fn push_shutter(transcript: &mut Transcript, transaction: u32, control_code: ShutterControl, pressed: bool) {
    let control = Channel::Control;
    transcript.push(control, Direction::Client, OPERATION_REQUEST, &operation_request(2, CONTROL_DEVICE, transaction, &[control_code as u32]));
    transcript.push(control, Direction::Client, START_DATA, &start_data(transaction, 2));
    transcript.push(control, Direction::Client, END_DATA, &sony_data(transaction, &[if pressed { 2 } else { 1 }, 0]));
    transcript.push(control, Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, transaction));
}

fn push_object(transcript: &mut Transcript, transaction: u32, handle: u32, data: &[u8]) {
    let control = Channel::Control;
    transcript.push(control, Direction::Client, OPERATION_REQUEST, &operation_request(1, GET_OBJECT, transaction, &[handle]));
    transcript.push(control, Direction::Camera, START_DATA, &start_data(transaction, data.len()));
    transcript.push(control, Direction::Camera, END_DATA, &sony_data(transaction, data));
    transcript.push(control, Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, transaction));
}

fn test_camera_options() -> CameraOptions {
    CameraOptions {
        name: NAME.into(),
        guid: GUID,
        handshake: HandshakeOptions { extended_attempts: 1, retry_delay: Duration::ZERO },
        readback_attempts: 1,
        readback_delay: Duration::ZERO,
        focus_hold: Duration::ZERO,
        capture_wake: Duration::ZERO,
        capture_after_full: Duration::ZERO,
        capture_timeout: Duration::from_millis(20),
    }
}

fn replay_camera(transcript: Transcript) -> TetherCamera {
    let transcript = Rc::new(transcript);
    let control = TranscriptLink::new(Rc::clone(&transcript), Channel::Control);
    let events = TranscriptLink::new(Rc::clone(&transcript), Channel::Events);
    let mut factory = ReplayFactory::new(vec![Box::new(control), Box::new(events)]);
    TetherCamera::open(&mut factory, test_camera_options()).expect("tether camera")
}

/// The successful handshake transcript, including the `0x2003` fallback that
/// opens the session. Every byte is written here explicitly so a regression in
/// the session's packet order fails with the expected/actual packet.
fn handshake_transcript() -> Transcript {
    let info = device_info();
    let extended = extended_info();
    let mut transcript = Transcript::default();
    let control = Channel::Control;
    let events = Channel::Events;
    let mut push = |direction, kind, payload: &[u8]| {
        transcript.push(control, direction, kind, payload);
    };

    push(Direction::Client, INIT_COMMAND_REQUEST, &init_payload(InitFormat::Standard, NAME, &GUID));
    push(Direction::Camera, INIT_COMMAND_ACK, &1u32.to_le_bytes());
    push(Direction::Client, OPERATION_REQUEST, &operation_request(1, GET_DEVICE_INFO, 1, &[]));
    push(Direction::Camera, START_DATA, &start_data(1, info.len()));
    push(Direction::Camera, END_DATA, &sony_data(1, &info));
    push(Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, 1));
    push(Direction::Client, OPERATION_REQUEST, &operation_request(1, SDIO_CONNECT, 2, &[1, 0, 0]));
    push(Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2003, 2));
    push(Direction::Client, OPERATION_REQUEST, &operation_request(0, OPEN_SESSION, 3, &[1]));
    push(Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, 3));
    push(Direction::Client, OPERATION_REQUEST, &operation_request(1, SDIO_CONNECT, 4, &[1, 0, 0]));
    push(Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, 4));
    push(Direction::Client, OPERATION_REQUEST, &operation_request(1, SDIO_CONNECT, 5, &[2, 0, 0]));
    push(Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, 5));
    push(Direction::Client, OPERATION_REQUEST, &operation_request(1, GET_DEVICE_INFO, 6, &[]));
    push(Direction::Camera, START_DATA, &start_data(6, info.len()));
    push(Direction::Camera, END_DATA, &sony_data(6, &info));
    push(Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, 6));
    push(Direction::Client, OPERATION_REQUEST, &operation_request(1, GET_EXTENDED_DEVICE_INFO, 7, &[0x12C, 1]));
    push(Direction::Camera, START_DATA, &start_data(7, extended.len()));
    push(Direction::Camera, END_DATA, &sony_data(7, &extended));
    push(Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, 7));
    push(Direction::Client, OPERATION_REQUEST, &operation_request(1, SDIO_CONNECT, 8, &[3, 0, 0]));
    push(Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, 8));

    transcript.push(events, Direction::Client, INIT_EVENT_REQUEST, &1u32.to_le_bytes());
    transcript
}

#[test]
fn init_payload_carries_guid_name_and_version() {
    let payload = init_payload(InitFormat::Standard, "abc", &GUID);
    assert_eq!(&payload[..16], &GUID);
    let units: Vec<u16> = "abc".encode_utf16().collect();
    let mut expected = Vec::new();
    for unit in &units {
        expected.extend_from_slice(&unit.to_le_bytes());
    }
    expected.extend_from_slice(&0u16.to_le_bytes());
    expected.extend_from_slice(&0x0001_0000u32.to_le_bytes());
    assert_eq!(&payload[16..], expected);

    let no_version = init_payload(InitFormat::NoVersion, "abc", &GUID);
    assert_eq!(&no_version[16..], &expected[..expected.len() - 4]);
}

#[test]
fn recorded_handshake_replays_exactly() {
    let transcript = Rc::new(handshake_transcript());
    let control = TranscriptLink::new(Rc::clone(&transcript), Channel::Control);
    let events = TranscriptLink::new(Rc::clone(&transcript), Channel::Events);
    let control_probe = control.probe();
    let events_probe = events.probe();
    let mut factory = ReplayFactory::new(vec![Box::new(control), Box::new(events)]);

    let mut session = PtpIpSession::connect(&mut factory, NAME, &GUID).expect("init");
    assert_eq!(session.init_format, InitFormat::Standard);
    assert_eq!(session.connection, 1);

    let report = session.sony_handshake(HandshakeOptions { extended_attempts: 1, retry_delay: Duration::ZERO }).expect("handshake");
    assert_eq!(report.device.manufacturer, "Sony Corporation");
    assert_eq!(report.device.model, "ZV-E10");
    assert_eq!(report.device.version, "2.00");
    assert_eq!(report.device.serial, "1234567");
    assert_eq!(report.sdio, [0x2001, 0x2001, 0x2001]);
    assert!(report.opened_session);
    let extended = report.extended.expect("extended info");
    assert_eq!(extended.protocol_version, 1);
    assert_eq!(extended.property_codes, vec![0x5007, 0xD21E]);
    assert_eq!(extended.control_codes, vec![0xD2C1]);

    assert_eq!(control_probe.remaining(), 0, "control transcript was not consumed exactly");
    assert_eq!(events_probe.remaining(), 0, "event transcript was not consumed exactly");
}

#[test]
fn init_falls_back_after_a_refusal() {
    let mut first = Transcript::default();
    first.push(Channel::Control, Direction::Client, INIT_COMMAND_REQUEST, &init_payload(InitFormat::Standard, NAME, &GUID));
    let mut refused = Vec::new();
    refused.extend_from_slice(&0x0000_0001u32.to_le_bytes());
    first.push(Channel::Control, Direction::Camera, INIT_FAIL, &refused);

    let mut second = Transcript::default();
    second.push(Channel::Control, Direction::Client, INIT_COMMAND_REQUEST, &init_payload(InitFormat::NoVersion, NAME, &GUID));
    second.push(Channel::Control, Direction::Camera, INIT_COMMAND_ACK, &2u32.to_le_bytes());
    let mut events = Transcript::default();
    events.push(Channel::Events, Direction::Client, INIT_EVENT_REQUEST, &2u32.to_le_bytes());

    let first = TranscriptLink::new(Rc::new(first), Channel::Control);
    let second = TranscriptLink::new(Rc::new(second), Channel::Control);
    let events = TranscriptLink::new(Rc::new(events), Channel::Events);
    let mut factory = ReplayFactory::new(vec![Box::new(first), Box::new(second), Box::new(events)]);

    let session = PtpIpSession::connect(&mut factory, NAME, &GUID).expect("fallback init");
    assert_eq!(session.init_format, InitFormat::NoVersion);
    assert_eq!(session.connection, 2);
}

#[test]
fn property_descriptors_parse_current_values_and_forms() {
    let mut data = vec![0u8; 8];
    // 0x5007 aperture: UINT16, writable, current 2200 (f/22.00).
    data.extend_from_slice(&0x5007u16.to_le_bytes());
    data.extend_from_slice(&4u16.to_le_bytes());
    data.push(1);
    data.push(1);
    data.extend_from_slice(&0u16.to_le_bytes());
    data.extend_from_slice(&2200u16.to_le_bytes());
    data.push(0);
    // 0xD21E ISO: UINT32, writable, enum [100, 200, 400], current 800.
    data.extend_from_slice(&0xD21Eu16.to_le_bytes());
    data.extend_from_slice(&6u16.to_le_bytes());
    data.push(1);
    data.push(1);
    data.extend_from_slice(&400u32.to_le_bytes());
    data.extend_from_slice(&800u32.to_le_bytes());
    data.push(2);
    data.extend_from_slice(&3u16.to_le_bytes());
    for value in [100u32, 200, 400] {
        data.extend_from_slice(&value.to_le_bytes());
    }
    data.extend_from_slice(&0u16.to_le_bytes());
    // 0x5005 white balance: read-only.
    data.extend_from_slice(&0x5005u16.to_le_bytes());
    data.extend_from_slice(&4u16.to_le_bytes());
    data.push(0);
    data.push(1);
    data.extend_from_slice(&0u16.to_le_bytes());
    data.extend_from_slice(&2u16.to_le_bytes());
    data.push(0);

    let descriptors = parse_property_descriptors(&data).expect("descriptors");
    assert_eq!(descriptors.len(), 3);
    let aperture = &descriptors[0];
    assert_eq!(aperture.code, 0x5007);
    assert_eq!(aperture.current_value, PtpValue::Unsigned(2200));
    assert!(aperture.can_set());
    let iso = &descriptors[1];
    assert_eq!(iso.current_value, PtpValue::Unsigned(800));
    assert_eq!(iso.allowed_values.as_deref(), Some(&[PtpValue::Unsigned(100), PtpValue::Unsigned(200), PtpValue::Unsigned(400)][..]));
    assert!(!descriptors[2].can_set());
}

#[test]
fn device_info_and_extended_info_parse() {
    let info = DeviceInfo::parse(&device_info()).expect("device info");
    assert_eq!(info.manufacturer, "Sony Corporation");
    assert_eq!(info.model, "ZV-E10");
    let extended = ExtendedDeviceInfo::parse(&extended_info()).expect("extended info");
    assert_eq!(extended.property_codes, vec![0x5007, 0xD21E]);
}

#[test]
fn extended_info_rejects_truncated_and_oversized_lists() {
    let valid = extended_info();
    for end in 0..valid.len() {
        assert!(ExtendedDeviceInfo::parse(&valid[..end]).is_err(), "accepted {end} bytes");
    }
    let mut oversized = valid.clone();
    oversized[2..6].copy_from_slice(&u32::MAX.to_le_bytes());
    assert!(ExtendedDeviceInfo::parse(&oversized).is_err());
    let mut trailing = valid;
    trailing.extend_from_slice(&[0, 0]);
    assert!(ExtendedDeviceInfo::parse(&trailing).is_err());
}

#[test]
fn rejected_handshake_stops_at_the_failed_phase() {
    for (transaction, stage) in [(4, "SDIO phase 1"), (5, "SDIO phase 2"), (6, "GetDeviceInfo after phase 2"), (8, "SDIO phase 3")] {
        // Init is owned by the host in this test.
        let mut transcript = handshake_transcript();
        transcript.entries.retain(|entry| entry.channel == Channel::Control);
        transcript.entries.drain(..2);
        let failed = transcript
            .entries
            .iter()
            .position(|entry| entry.kind == OPERATION_RESPONSE && entry.payload == operation_response(0x2001, transaction))
            .expect("response");
        transcript.entries[failed].payload = operation_response(0xA101, transaction);
        transcript.entries.truncate(failed + 1);
        let control = TranscriptLink::new(Rc::new(transcript), Channel::Control);
        let mut session = PtpIpSession::from_links(Box::new(control), None);
        let error = session.sony_handshake(HandshakeOptions { extended_attempts: 1, retry_delay: Duration::ZERO }).expect_err("rejected phase");
        let message = error.to_string();
        assert!(message.contains(stage) && message.contains("0xA101"), "{message}");
    }
}

#[test]
fn malformed_extended_info_does_not_advance_to_phase_three() {
    let mut transcript = handshake_transcript();
    transcript.entries.retain(|entry| entry.channel == Channel::Control);
    transcript.entries.drain(..2);
    let extended = transcript
        .entries
        .iter()
        .position(|entry| entry.kind == OPERATION_REQUEST && entry.payload == operation_request(1, GET_EXTENDED_DEVICE_INFO, 7, &[0x12C, 1]))
        .expect("extended request");
    transcript.entries.truncate(extended);
    // Both supported parameter formats return a truncated list.
    for (transaction, parameters) in [(7, vec![0x12C, 1]), (8, vec![0x12C])] {
        transcript.push(Channel::Control, Direction::Client, OPERATION_REQUEST, &operation_request(1, GET_EXTENDED_DEVICE_INFO, transaction, &parameters));
        transcript.push(Channel::Control, Direction::Camera, START_DATA, &start_data(transaction, 2));
        transcript.push(Channel::Control, Direction::Camera, END_DATA, &sony_data(transaction, &[0x2C, 1]));
        transcript.push(Channel::Control, Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, transaction));
    }
    let control = TranscriptLink::new(Rc::new(transcript), Channel::Control);
    let probe = control.probe();
    let mut session = PtpIpSession::from_links(Box::new(control), None);
    let error = session.sony_handshake(HandshakeOptions { extended_attempts: 1, retry_delay: Duration::ZERO }).expect_err("malformed reply");
    assert!(error.to_string().starts_with("GetExtendedDeviceInfo:"), "{error}");
    assert_eq!(probe.remaining(), 0);
}

/// A host-image package with the file at offset 12 and its ObjectInfo after
/// it, matching the `0xFFFFC003` shape.
fn captured_package(jpeg: &[u8], name: &str) -> Vec<u8> {
    let units: Vec<u16> = name.encode_utf16().collect();
    let info_offset = 12 + jpeg.len();
    let mut info = vec![0u8; 0x35];
    info[4..6].copy_from_slice(&0x3801u16.to_le_bytes());
    info[0x34] = units.len() as u8;
    for unit in &units {
        info.extend_from_slice(&unit.to_le_bytes());
    }
    let mut package = Vec::new();
    package.extend_from_slice(&12u32.to_le_bytes());
    package.extend_from_slice(&(jpeg.len() as u32).to_le_bytes());
    package.extend_from_slice(&(info_offset as u32).to_le_bytes());
    package.extend_from_slice(jpeg);
    package.extend_from_slice(&info);
    package
}

#[test]
fn captured_image_package_names_the_file() {
    let jpeg = [0xFF, 0xD8, 1, 2, 3, 0xFF, 0xD9];
    let package = captured_package(&jpeg, "DSC02782.JPG");

    let captured = CapturedImage::parse(&package).expect("captured image");
    assert_eq!(captured.data, jpeg);
    assert_eq!(captured.name, "DSC02782.JPG");
    assert_eq!(captured.format_code, 0x3801);
}

#[test]
fn live_view_jpeg_is_trimmed_to_the_end_marker() {
    let jpeg = [0xFF, 0xD8, 9, 8, 7, 0xFF, 0xD9];
    let mut frame = Vec::new();
    frame.extend_from_slice(&12u32.to_le_bytes());
    frame.extend_from_slice(&((jpeg.len() + 4) as u32).to_le_bytes());
    frame.extend_from_slice(&0u32.to_le_bytes());
    frame.extend_from_slice(&jpeg);
    frame.extend_from_slice(&[0xAA; 4]);
    assert_eq!(jpeg_from_live_view(&frame).as_deref(), Some(&jpeg[..]));
}

#[test]
fn event_payload_is_code_transaction_and_parameters() {
    let mut payload = Vec::new();
    payload.extend_from_slice(&0xC20Cu16.to_le_bytes());
    payload.extend_from_slice(&7u32.to_le_bytes());
    payload.extend_from_slice(&0x5007u32.to_le_bytes());
    let event = Event::parse(&payload).expect("event");
    assert_eq!(event.code, 0xC20C);
    assert_eq!(event.transaction_id, 7);
    assert_eq!(event.parameters, vec![0x5007]);
}

#[test]
fn transcript_text_round_trips() {
    let mut transcript = Transcript::default();
    transcript.push(Channel::Control, Direction::Client, INIT_COMMAND_REQUEST, &GUID);
    transcript.push(Channel::Control, Direction::Camera, INIT_COMMAND_ACK, &[1, 0, 0, 0]);
    transcript.push(Channel::Events, Direction::Client, INIT_EVENT_REQUEST, &[1, 0, 0, 0]);
    let text = transcript.to_text();
    assert!(text.starts_with("pc-ptpip-replay 1\n"));
    assert_eq!(Transcript::parse(&text).expect("parse"), transcript);
    assert!(Transcript::parse("wrong\n").is_err());
}

#[test]
fn tcp_link_keeps_packet_boundaries_across_short_reads() {
    let listener = TcpListener::bind("127.0.0.1:0").expect("bind");
    let address = listener.local_addr().expect("address");
    let server = std::thread::spawn(move || {
        let (mut socket, _) = listener.accept().expect("accept");
        let frame = |kind: u32, payload: &[u8]| {
            let mut bytes = Vec::new();
            bytes.extend_from_slice(&((8 + payload.len()) as u32).to_le_bytes());
            bytes.extend_from_slice(&kind.to_le_bytes());
            bytes.extend_from_slice(payload);
            bytes
        };
        let first = frame(INIT_COMMAND_ACK, &[1, 0, 0, 0]);
        let (header, body) = first.split_at(8);
        socket.write_all(header).expect("header");
        socket.flush().expect("flush");
        std::thread::sleep(Duration::from_millis(30));
        socket.write_all(body).expect("body");
        let mut pair = frame(0x0008, &[2, 0, 0, 0]);
        pair.extend_from_slice(&frame(0x0008, &[3, 0, 0, 0]));
        socket.write_all(&pair).expect("pair");
    });
    let stream = TcpStream::connect(address).expect("connect");
    let mut link = TcpLink::new(stream).expect("link");
    let (kind, payload) = link.read_packet().expect("first");
    assert_eq!((kind, payload), (INIT_COMMAND_ACK, vec![1, 0, 0, 0]));
    let (kind, payload) = link.read_packet().expect("second");
    assert_eq!((kind, payload), (0x0008, vec![2, 0, 0, 0]));
    let (kind, payload) = link.read_packet().expect("third");
    assert_eq!((kind, payload), (0x0008, vec![3, 0, 0, 0]));
    server.join().expect("server");
}

/// After one Sony-framed read, a property write goes whole in EndData. This is
/// the write half of the framing rule: a Data packet there leaves the body's
/// data phase open.
#[test]
fn sony_framed_write_and_focus_follow_the_probe() {
    let mut transcript = Transcript::default();
    let control = Channel::Control;
    transcript.push(control, Direction::Client, OPERATION_REQUEST, &operation_request(1, GET_DEVICE_PROPERTY_VALUE, 1, &[0x5005]));
    transcript.push(control, Direction::Camera, START_DATA, &start_data(1, 2));
    transcript.push(control, Direction::Camera, END_DATA, &sony_data(1, &[0x02, 0x00]));
    transcript.push(control, Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, 1));

    transcript.push(control, Direction::Client, OPERATION_REQUEST, &operation_request(2, SET_DEVICE_PROPERTY_VALUE, 2, &[0x5005]));
    transcript.push(control, Direction::Client, START_DATA, &start_data(2, 2));
    transcript.push(control, Direction::Client, END_DATA, &sony_data(2, &[0x02, 0x00]));
    transcript.push(control, Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, 2));

    for transaction in [3, 4] {
        transcript.push(control, Direction::Client, OPERATION_REQUEST, &operation_request(2, CONTROL_DEVICE, transaction, &[ShutterControl::Half as u32]));
        transcript.push(control, Direction::Client, START_DATA, &start_data(transaction, 2));
        let pressed = if transaction == 3 { 2 } else { 1 };
        transcript.push(control, Direction::Client, END_DATA, &sony_data(transaction, &[pressed, 0]));
        transcript.push(control, Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, transaction));
    }

    let transcript = Rc::new(transcript);
    let control = TranscriptLink::new(Rc::clone(&transcript), Channel::Control);
    let probe = control.probe();
    let mut session = PtpIpSession::from_links(Box::new(control), None);
    assert_eq!(session.get_property_value(0x5005).expect("read"), vec![0x02, 0x00]);
    assert!(session.sony_framing());
    session.set_property_value(0x5005, &[0x02, 0x00]).expect("write");
    session.focus_with_delay(Duration::ZERO).expect("focus");
    assert_eq!(probe.remaining(), 0);
}

#[test]
fn capture_presses_s1_then_s2_and_releases_both() {
    let mut transcript = Transcript::default();
    let control = Channel::Control;
    // One Sony-framed property read switches the session to the write framing
    // the body requires for ControlDevice.
    transcript.push(control, Direction::Client, OPERATION_REQUEST, &operation_request(1, GET_DEVICE_PROPERTY_VALUE, 1, &[0x5005]));
    transcript.push(control, Direction::Camera, START_DATA, &start_data(1, 2));
    transcript.push(control, Direction::Camera, END_DATA, &sony_data(1, &[0x02, 0x00]));
    transcript.push(control, Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, 1));

    for (transaction, (press, control_code)) in
        (2..).zip([(true, ShutterControl::Half), (true, ShutterControl::Full), (false, ShutterControl::Full), (false, ShutterControl::Half)])
    {
        transcript.push(control, Direction::Client, OPERATION_REQUEST, &operation_request(2, CONTROL_DEVICE, transaction, &[control_code as u32]));
        transcript.push(control, Direction::Client, START_DATA, &start_data(transaction, 2));
        transcript.push(control, Direction::Client, END_DATA, &sony_data(transaction, &[if press { 2 } else { 1 }, 0]));
        transcript.push(control, Direction::Camera, OPERATION_RESPONSE, &operation_response(0x2001, transaction));
    }

    let transcript = Rc::new(transcript);
    let control = TranscriptLink::new(Rc::clone(&transcript), Channel::Control);
    let probe = control.probe();
    let mut session = PtpIpSession::from_links(Box::new(control), None);
    session.get_property_value(0x5005).expect("read");
    session.capture_with_delays(Duration::ZERO, Duration::ZERO).expect("capture");
    assert_eq!(probe.remaining(), 0);
}

#[test]
fn live_view_frame_is_extracted_from_the_package() {
    let mut transcript = handshake_transcript();
    let properties = property_info(800, 0x0002);
    push_property_read(&mut transcript, 9, &properties);
    let jpeg = [0xFF, 0xD8, 9, 8, 7, 0xFF, 0xD9];
    let mut package = Vec::new();
    package.extend_from_slice(&8u32.to_le_bytes());
    package.extend_from_slice(&(jpeg.len() as u32).to_le_bytes());
    package.extend_from_slice(&jpeg);
    push_object(&mut transcript, 10, LIVE_VIEW_HANDLE, &package);

    let mut camera = replay_camera(transcript);
    assert_eq!(camera.live_view_frame().expect("live view frame"), jpeg);
    assert!(!camera.live_viewing());
    camera.set_live_view(true);
    assert!(camera.live_viewing());
}

#[test]
fn live_view_warmup_replies_keep_the_session_available_for_a_frame() {
    let mut transcript = handshake_transcript();
    push_property_read(&mut transcript, 9, &property_info(800, 0x0002));
    for (transaction, code) in [(10, 0x2009), (11, 0x200F), (12, 0x2002)] {
        transcript.push(Channel::Control, Direction::Client, OPERATION_REQUEST, &operation_request(1, GET_OBJECT, transaction, &[LIVE_VIEW_HANDLE]));
        // A Sony warm-up reply can include a placeholder data phase.
        transcript.push(Channel::Control, Direction::Camera, START_DATA, &start_data(transaction, 16));
        transcript.push(Channel::Control, Direction::Camera, END_DATA, &sony_data(transaction, &[0; 16]));
        transcript.push(Channel::Control, Direction::Camera, OPERATION_RESPONSE, &operation_response(code, transaction));
    }
    let jpeg = [0xFF, 0xD8, 9, 8, 7, 0xFF, 0xD9];
    let mut package = Vec::new();
    package.extend_from_slice(&8u32.to_le_bytes());
    package.extend_from_slice(&(jpeg.len() as u32).to_le_bytes());
    package.extend_from_slice(&jpeg);
    push_object(&mut transcript, 13, LIVE_VIEW_HANDLE, &package);

    let mut camera = replay_camera(transcript);
    assert!(matches!(camera.live_view_frame(), Err(crate::Error::LiveViewNotReady(0x2009))));
    assert!(matches!(camera.live_view_frame(), Err(crate::Error::LiveViewNotReady(0x200F))));
    assert!(matches!(camera.live_view_frame(), Err(crate::Error::Protocol(_))));
    assert_eq!(camera.live_view_frame().expect("frame after warm-up"), jpeg);
}

#[test]
fn live_view_handle_is_the_sony_object() {
    // A guard on the constant the page depends on; the transport treats it as
    // opaque and never invents a second live-view path.
    assert_eq!(LIVE_VIEW_HANDLE, 0xFFFF_C002);
    assert_eq!(GET_DEVICE_PROPERTY_VALUE, 0x9204);
    assert_eq!(SET_DEVICE_PROPERTY_VALUE, 0x9205);
    assert_eq!(DATA, 0x000A);
    assert_eq!(END_DATA, 0x000C);
    assert_eq!(OPERATION_REQUEST, 0x0006);
    assert_eq!(OPERATION_RESPONSE, 0x0007);
}

#[test]
fn tether_camera_maps_the_body_and_confirms_a_property_write() {
    let mut transcript = handshake_transcript();
    let properties = property_info(800, 0x0002);
    push_property_read(&mut transcript, 9, &properties);
    // camera.set("iso", 1.0) writes the last ISO choice, then reads it back.
    push_property_write(&mut transcript, 10, 0xD21E, &12800u32.to_le_bytes());
    push_property_value(&mut transcript, 11, 0xD21E, &12800u32.to_le_bytes());
    // White balance at position 1.0 writes Color Temp and confirms it.
    push_property_write(&mut transcript, 12, 0x5005, &0x8012u16.to_le_bytes());
    push_property_value(&mut transcript, 13, 0x5005, &0x8012u16.to_le_bytes());
    // Focus is one S1 press/release pair.
    push_shutter(&mut transcript, 14, ShutterControl::Half, true);
    push_shutter(&mut transcript, 15, ShutterControl::Half, false);
    // Capture is S1 → S2 → release S2 → release S1.
    push_shutter(&mut transcript, 16, ShutterControl::Half, true);
    push_shutter(&mut transcript, 17, ShutterControl::Full, true);
    push_shutter(&mut transcript, 18, ShutterControl::Full, false);
    push_shutter(&mut transcript, 19, ShutterControl::Half, false);

    let mut camera = replay_camera(transcript);
    let snapshot = camera.snapshot();
    assert_eq!(snapshot.model, "ZV-E10");
    assert_eq!(snapshot.property_count, 6);
    assert_eq!(snapshot.shutter, "1/8");
    assert_eq!(snapshot.aperture, "f/4");
    assert_eq!(snapshot.iso, "800");
    assert_eq!(snapshot.ev, "+0.0");
    assert_eq!(snapshot.wb, "AWB");
    assert_eq!(snapshot.aspect, "4:3");
    assert!((snapshot.values.aperture - 3.0 / 8.0).abs() < 1e-9);

    camera.set("iso", 1.0).expect("ISO write");
    assert_eq!(camera.snapshot().iso, "12800");
    camera.set("wb", 1.0).expect("white balance write");
    assert_eq!(camera.snapshot().wb, "5600K");
    camera.focus().expect("focus");
    assert_eq!(camera.snapshot().focus, "AF-S 已合焦");
    camera.capture().expect("capture");
    assert_eq!(camera.snapshot().shots, 1);
}

#[test]
fn tether_camera_writes_and_confirms_the_aspect_ratio() {
    let mut transcript = handshake_transcript();
    push_property_read(&mut transcript, 9, &property_info(800, 0x0002));
    push_property_write(&mut transcript, 10, 0xD211, &4u16.to_le_bytes());
    push_property_value(&mut transcript, 11, 0xD211, &4u16.to_le_bytes());

    let mut camera = replay_camera(transcript);
    assert_eq!(camera.snapshot().aspect, "4:3");
    camera.set("aspect", 1.0).expect("aspect write");
    assert_eq!(camera.snapshot().aspect, "1:1");
}

#[test]
fn tether_camera_rejects_a_read_only_property() {
    let mut transcript = handshake_transcript();
    let mut properties = property_info(800, 0x0002);
    // Clear the ISO descriptor's get/set byte, leaving a real read-only value.
    let iso_at = properties.windows(2).position(|window| window == 0xD21Eu16.to_le_bytes()).expect("ISO descriptor");
    properties[iso_at + 4] = 0;
    push_property_read(&mut transcript, 9, &properties);

    let transcript = Rc::new(transcript);
    let control = TranscriptLink::new(Rc::clone(&transcript), Channel::Control);
    let events = TranscriptLink::new(Rc::clone(&transcript), Channel::Events);
    let mut factory = ReplayFactory::new(vec![Box::new(control), Box::new(events)]);
    let mut camera = TetherCamera::open(&mut factory, test_camera_options()).expect("tether camera");
    let error = camera.set("iso", 1.0).expect_err("read-only write");
    assert!(error.to_string().contains("read-only"), "{error}");
}

#[test]
fn a_read_only_standard_shutter_uses_the_vendor_property() {
    let mut transcript = handshake_transcript();
    let mut properties = property_info(800, 0x0002);
    // The body describes 0x500D but refuses a write; Sony's 0xD20D is the
    // writable shutter. Picking the standard code here would fail every dial
    // move on a real ZV-E10.
    let shutter_at = properties.windows(2).position(|window| window == 0x500Du16.to_le_bytes()).expect("standard shutter descriptor");
    properties[shutter_at + 4] = 0;
    let choices = [0x0001_007Du32, 0x0001_0032, 0x0001_0019];
    append_descriptor(
        &mut properties,
        0xD20D,
        6,
        &choices[0].to_le_bytes(),
        &choices[0].to_le_bytes(),
        2,
        &allowed_tail(6, &[i64::from(choices[0]), i64::from(choices[1]), i64::from(choices[2])]),
    );
    push_property_read(&mut transcript, 9, &properties);
    push_property_write(&mut transcript, 10, 0xD20D, &choices[0].to_le_bytes());
    push_property_value(&mut transcript, 11, 0xD20D, &choices[0].to_le_bytes());

    let mut camera = replay_camera(transcript);
    assert_eq!(camera.snapshot().shutter, "1/8", "the standard property still reports the exposure");
    camera.set("shutter", 0.0).expect("vendor shutter write");
    assert_eq!(camera.snapshot().values.shutter, 0.0);
}

#[test]
fn capture_fetches_the_object_named_by_d215() {
    let mut transcript = handshake_transcript();
    let properties = property_info(800, 0x0002);
    push_property_read(&mut transcript, 9, &properties);
    push_shutter(&mut transcript, 10, ShutterControl::Half, true);
    push_shutter(&mut transcript, 11, ShutterControl::Full, true);
    push_shutter(&mut transcript, 12, ShutterControl::Full, false);
    push_shutter(&mut transcript, 13, ShutterControl::Half, false);
    // The body names the new object, then answers GetObject for that handle.
    let handle: u32 = 0x1234_5678;
    push_property_value(&mut transcript, 14, 0xD215, &handle.to_le_bytes());
    let jpeg = [0xFF, 0xD8, 1, 2, 3, 0xFF, 0xD9];
    let package = captured_package(&jpeg, "DSC02782.JPG");
    push_object(&mut transcript, 15, handle, &package);

    let mut camera = replay_camera(transcript);
    let image = camera.capture_and_fetch().expect("capture and fetch");
    assert_eq!(image.name, "DSC02782.JPG");
    assert_eq!(image.data, jpeg);
    assert_eq!(image.format_code, 0x3801);
    assert_eq!(camera.snapshot().shots, 1);
}

#[test]
fn capture_fetches_the_host_package_when_d215_reports_the_ram_range() {
    let mut transcript = handshake_transcript();
    let properties = property_info(800, 0x0002);
    push_property_read(&mut transcript, 9, &properties);
    push_shutter(&mut transcript, 10, ShutterControl::Half, true);
    push_shutter(&mut transcript, 11, ShutterControl::Full, true);
    push_shutter(&mut transcript, 12, ShutterControl::Full, false);
    push_shutter(&mut transcript, 13, ShutterControl::Half, false);
    // A PC-tethered body does not name an object handle: 0xD215 sits in the
    // RAM range until the host reads the package (S35).
    push_property_value(&mut transcript, 14, 0xD215, &0x8001u32.to_le_bytes());
    let jpeg = [0xFF, 0xD8, 9, 8, 7, 0xFF, 0xD9];
    let package = captured_package(&jpeg, "DSC02783.JPG");
    push_object(&mut transcript, 15, 0xFFFF_C003, &package);

    let mut camera = replay_camera(transcript);
    let image = camera.capture_and_fetch().expect("capture and fetch host package");
    assert_eq!(image.name, "DSC02783.JPG");
    assert_eq!(image.data, jpeg);
    assert_eq!(camera.snapshot().shots, 1);
}
