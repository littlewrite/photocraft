#!/usr/bin/env python3
"""PTP/IP probe for a Sony body in Wi-Fi PC Remote mode.

Mirrors the protocol the Rust engine has to speak, so the sequence proven here
ports one-to-one to the mobile cores:

    init handshake -> event channel -> OpenSession -> Sony SDIO phases 1..3
    -> property reads/writes -> live view frames -> optional S1/AF and shutter

    python3 ptpip_probe.py --host 192.168.31.32
    python3 ptpip_probe.py --host 192.168.31.32 --live-view 10 --save-dir /tmp/lv
    python3 ptpip_probe.py --host 192.168.31.32 --set 0xD21E=800 --focus
    python3 ptpip_probe.py --host 192.168.31.32 --capture

The shutter is only pressed with --capture. --focus presses S1, which focuses
without taking a photo.
"""

import argparse
import os
import socket
import struct
import sys
import time
import uuid

# --- PTP/IP packet types (CIPA DC-005) -------------------------------------
INIT_COMMAND_REQUEST = 0x0001
INIT_COMMAND_ACK = 0x0002
INIT_EVENT_REQUEST = 0x0003
INIT_FAIL = 0x0005
OPERATION_REQUEST = 0x0006
OPERATION_RESPONSE = 0x0007
EVENT = 0x0008
START_DATA = 0x0009
DATA = 0x000A
END_DATA = 0x000C

# --- PTP opcodes ------------------------------------------------------------
GET_DEVICE_INFO = 0x1001
OPEN_SESSION = 0x1002
CLOSE_SESSION = 0x1003
GET_STORAGE_IDS = 0x1004
GET_OBJECT_HANDLES = 0x1007
GET_OBJECT_INFO = 0x1008
GET_OBJECT = 0x1009
SDIO_CONNECT = 0x9201
GET_EXTENDED_DEVICE_INFO = 0x9202
GET_DEVICE_PROPERTY_VALUE = 0x9204
SET_DEVICE_PROPERTY_VALUE = 0x9205
CONTROL_DEVICE = 0x9207
GET_ALL_DEVICE_PROPERTY_INFO = 0x9209
SET_CONTENTS_TRANSFER_MODE = 0x9212

OK = 0x2001
SESSION_NOT_OPEN = 0x2003

# ControlDevice codes: S1 is focus, S2 is the shutter.
SHUTTER_HALF = 0xD2C1
SHUTTER_FULL = 0xD2C2
PRESSED = b"\x02\x00"
RELEASED = b"\x01\x00"

LIVE_VIEW_HANDLE = 0xFFFFC002
ALL_STORAGES = 0xFFFFFFFF
ACCESS_DENIED = 0x2013

DATA_IN_OPCODES = {
    0x1001, 0x1004, 0x1007, 0x1008, 0x1009, 0x100A, 0x1014, 0x1015, 0x101B,
    0x9201, 0x9202, 0x9203, 0x9204, 0x9206, 0x9209, 0x9211,
}

QUIET_OPCODES = {0x1009, 0x100A, 0x9203, 0x9211}

PROPERTIES = [
    (0xD218, "battery %", "percent"),
    (0x5001, "battery (standard)", "percent"),
    (0x5007, "aperture", "f"),
    (0x5008, "focal length", "mm"),
    (0x500D, "shutter (x10000)", "shutter_std"),
    (0xD20D, "shutter", "shutter_vendor"),
    (0x500F, "ISO (standard)", "plain"),
    (0xD21E, "ISO", "plain"),
    (0x5010, "exposure comp", "ev"),
    (0x5005, "white balance", "plain"),
    (0x500A, "focus mode", "plain"),
    (0x500E, "shooting mode", "plain"),
    (0xD26A, "live view quality", "plain"),
    (0xD269, "file format", "plain"),
    (0xD215, "last captured handle", "handle"),
]

TRACE = bool(os.environ.get("PC_PTPIP_TRACE"))

GUID_PATH = os.path.expanduser("~/.photocraft-ptpip-guid")


def log(kind, message):
    print(f"[{kind:4}] {message}", flush=True)


def frame(kind, payload):
    return struct.pack("<II", 8 + len(payload), kind) + payload


def client_guid():
    """The body keeps one client record per GUID; a random GUID per run leaves
    stale records behind and the next connection is refused as already paired."""
    try:
        with open(GUID_PATH) as handle:
            return uuid.UUID(handle.read().strip()).bytes
    except (OSError, ValueError):
        guid = uuid.uuid4()
        try:
            with open(GUID_PATH, "w") as handle:
                handle.write(str(guid))
        except OSError:
            pass
        return guid.bytes


def init_payload(name, fmt):
    guid = client_guid()
    units = name.encode("utf-16-le") + b"\x00\x00"
    version = struct.pack("<I", 0x00010000)
    if fmt == "standard":
        return guid + units + version
    if fmt == "noVersion":
        return guid + units
    if fmt == "lengthPrefixed":
        return guid + bytes([len(name) + 1]) + units + version
    if fmt == "lengthPrefixedNoVersion":
        return guid + bytes([len(name) + 1]) + units
    if fmt == "lengthPrefixedWith32BitLength":
        return guid + struct.pack("<I", len(name) + 1) + units + version
    if fmt == "versionOnly":
        return guid + version
    raise ValueError(fmt)


INIT_FORMATS = ["standard", "noVersion", "lengthPrefixed",
                "lengthPrefixedNoVersion", "lengthPrefixedWith32BitLength",
                "versionOnly"]


class Channel:
    """One TCP connection speaking PTP/IP's length-prefixed packets.

    Reads never consume a header without its payload: a short read that takes
    the 8-byte header and times out in the body would leave every following
    packet shifted by 8 bytes, which is what a body answers with a bogus length
    like 0xFFFFC203. The buffer keeps whatever arrived and the next read
    continues from the packet boundary.
    """

    def __init__(self, host, port, timeout=4.0, label="control"):
        self.label = label
        self.sock = socket.create_connection((host, port), timeout=timeout)
        self.sock.settimeout(timeout)
        self.buffer = b""

    def send(self, data):
        self.sock.sendall(data)

    def close(self):
        try:
            self.sock.close()
        except OSError:
            pass

    def read(self, deadline):
        """Next whole packet before `deadline`, or None when the budget runs out."""
        while True:
            if len(self.buffer) >= 8:
                length, kind = struct.unpack("<II", self.buffer[:8])
                if TRACE:
                    log("trace", f"{self.label} packet type=0x{kind:04X} length={length}")
                if length < 8 or length > 64 * 1024 * 1024:
                    raise ValueError(f"bad packet length {length} "
                                     f"header={self.buffer[:8].hex()}")
                if len(self.buffer) >= length:
                    payload = self.buffer[8:length]
                    self.buffer = self.buffer[length:]
                    return kind, payload
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                return None
            self.sock.settimeout(remaining)
            try:
                chunk = self.sock.recv(65536)
            except (socket.timeout, TimeoutError):
                return None
            except BlockingIOError:
                return None
            if not chunk:
                raise ConnectionError("camera closed the connection")
            self.buffer += chunk

    def packet(self, timeout=4.0):
        result = self.read(time.monotonic() + timeout)
        if result is None:
            raise TimeoutError(f"{self.label} channel timed out")
        return result

    def drain(self, budget):
        """Whole packets only. `budget` of 0 takes whatever has fully arrived."""
        deadline = time.monotonic() + budget
        packets = []
        while True:
            result = self.read(deadline)
            if result is None:
                return packets
            packets.append(result)


class Camera:
    def __init__(self, host, port, name):
        self.host, self.port, self.name = host, port, name
        self.control = None
        self.events = None
        self.transaction = 1
        self.format = None
        self.sony_framing = False
        self.connected = False
        self.completed = None
        self.events_seen = []

    # -- connection ---------------------------------------------------------

    def connect(self):
        last = None
        for fmt in INIT_FORMATS:
            channel = None
            try:
                channel = Channel(self.host, self.port)
                channel.send(frame(INIT_COMMAND_REQUEST, init_payload(self.name, fmt)))
                kind, payload = self._init_answer(channel, 5.0)
                if kind == INIT_FAIL:
                    reason = struct.unpack("<I", payload[:4])[0] if len(payload) >= 4 else 0
                    raise ConnectionError(f"refused (0x{reason:08X})")
                if kind != INIT_COMMAND_ACK:
                    raise ConnectionError(f"unexpected packet 0x{kind:04X}")
                connection = struct.unpack("<I", payload[:4])[0]
                events = Channel(self.host, self.port, label="events")
                events.send(frame(INIT_EVENT_REQUEST, struct.pack("<I", connection)))
                self.control, self.events = channel, events
                self.format, self.connected = fmt, True
                log("ok", f"init as {fmt}, connection {connection} "
                          f"({self.host}:{self.port})")
                return
            except Exception as error:  # noqa: BLE001 - every format is tried
                last = f"{fmt}: {error}"
                log("warn", f"init as {fmt} failed: {error}")
                if channel:
                    channel.close()
        raise ConnectionError(f"no init format accepted ({last})")

    @staticmethod
    def _init_answer(channel, seconds):
        channel.sock.settimeout(seconds)
        try:
            return channel.packet()
        finally:
            channel.sock.settimeout(4.0)

    def close(self):
        if self.control and self.connected:
            self.connected = False
            try:
                self.control.send(frame(OPERATION_REQUEST, struct.pack(
                    "<IHI", 0, CLOSE_SESSION, self.transaction)))
                self.transaction += 1
                self._read_response(self.transaction - 1, 2.0, logs=False)
                log("info", "CloseSession answered")
            except Exception as error:  # noqa: BLE001 - closing is best effort
                log("warn", f"CloseSession failed: {error}")
        for channel in (self.events, self.control):
            if channel:
                channel.close()

    # -- operations ---------------------------------------------------------

    def send(self, opcode, params=(), out_data=None, timeout=8.0):
        tid = self.transaction
        self.transaction += 1
        phase = 2 if out_data is not None else (1 if opcode in DATA_IN_OPCODES else 0)
        payload = struct.pack("<IHI", phase, opcode, tid)
        for value in params:
            payload += struct.pack("<I", value)
        # A late answer from an abandoned operation, or a stray event the body
        # queued, would be read as this operation's reply.
        for kind, payload in self.control.drain(0.0):
            if kind == EVENT:
                self._note_event(payload)
        self.control.send(frame(OPERATION_REQUEST, payload))
        if out_data is not None:
            self.control.send(frame(START_DATA, struct.pack("<IQ", tid, len(out_data))))
            if self.sony_framing:
                # A Sony body takes a write whole in EndData; the same bytes in a
                # Data packet leave its data phase open and it never answers.
                self.control.send(frame(END_DATA, struct.pack("<I", tid) + out_data))
            else:
                if out_data:
                    self.control.send(frame(DATA, out_data))
                self.control.send(frame(END_DATA, b""))
        return self._read_response(tid, timeout, logs=opcode not in QUIET_OPCODES)

    def _read_response(self, tid, timeout, logs):
        deadline = time.monotonic() + timeout
        chunks, expected, data_tid = [], None, None
        while True:
            packet = self.control.read(deadline)
            if packet is None:
                raise TimeoutError(f"transaction {tid} timed out")
            kind, payload = packet
            if kind == START_DATA:
                owner = struct.unpack("<I", payload[:4])[0]
                data_tid = tid if owner == tid else None
                if data_tid == tid:
                    chunks, expected = [], struct.unpack("<I", payload[4:8])[0]
                    if logs:
                        log("info", f"data phase {tid} start, {expected} bytes")
            elif kind in (DATA, END_DATA):
                if data_tid != tid:
                    continue
                chunks.append(payload)
                if kind == END_DATA:
                    self.completed = self._assemble(chunks, expected)
                    chunks, data_tid = [], None
                    if logs:
                        log("info", f"data phase {tid} end, {len(self.completed)} bytes")
            elif kind == OPERATION_RESPONSE:
                code, owner = struct.unpack("<HI", payload[:6])
                if owner != tid:
                    continue
                data = self.completed if self.completed is not None else b""
                self.completed = None
                return data, code
            elif kind == EVENT:
                self._note_event(payload)

    def _assemble(self, chunks, expected):
        if not chunks:
            return b""
        raw = sum(len(c) for c in chunks)
        if expected is not None and raw == expected + 4 * len(chunks):
            if not self.sony_framing:
                self.sony_framing = True
                log("info", "Sony data framing detected")
            return b"".join(c[4:] for c in chunks)
        return b"".join(c[4:] for c in chunks) if self.sony_framing else b"".join(chunks)

    # -- events -------------------------------------------------------------

    def _note_event(self, payload):
        code, _ = struct.unpack("<HI", payload[:6])
        params = [struct.unpack("<I", payload[o:o + 4])[0]
                  for o in range(6, len(payload) - 3, 4)]
        self.events_seen.append((code, params))
        log("event", f"0x{code:04X} params={[hex(p) for p in params]}")

    def drain_events(self, budget=0.05):
        if not self.events:
            return
        try:
            for kind, payload in self.events.drain(budget):
                if kind == EVENT:
                    self._note_event(payload)
        except (OSError, ValueError):
            pass


# --- Sony handshake ---------------------------------------------------------

def ptp_string(data, offset):
    if offset >= len(data):
        return None, offset
    count = data[offset]
    offset += 1
    if count == 0:
        return "", offset
    text = data[offset:offset + count * 2].decode("utf-16-le", "replace")
    return text.rstrip("\x00"), offset + count * 2


def parse_device_info(data):
    """Standard PTP DeviceInfo: version fields, vendor string, functional mode,
    five value lists, then manufacturer, model, version and serial."""
    try:
        offset = 8
        _, offset = ptp_string(data, offset)
        offset += 2
        for _ in range(5):
            count = struct.unpack("<I", data[offset:offset + 4])[0]
            offset += 4 + count * 2
        manufacturer, offset = ptp_string(data, offset)
        model, offset = ptp_string(data, offset)
        version, offset = ptp_string(data, offset)
        serial, offset = ptp_string(data, offset)
        return manufacturer, model, version, serial
    except Exception:  # noqa: BLE001 - a body may lay the list out differently
        return None, None, None, None


def property_value(buf, offset, data_type):
    if data_type == 0xFFFF:
        count = buf[offset]
        offset += 1
        text = buf[offset:offset + count * 2].decode("utf-16-le", "replace")
        return text.rstrip("\x00"), offset + count * 2
    if data_type & 0x4000:
        count = struct.unpack("<I", buf[offset:offset + 4])[0]
        offset += 4
        items = []
        for _ in range(count):
            item, offset = property_value(buf, offset, data_type & ~0x4000)
            items.append(item)
        return items, offset
    width = {1: 1, 2: 1, 3: 2, 4: 2, 5: 4, 6: 4, 7: 8, 8: 8}[data_type]
    raw = int.from_bytes(buf[offset:offset + width], "little")
    if data_type in (1, 3, 5, 7) and raw >> (width * 8 - 1):
        raw -= 1 << (width * 8)
    return raw, offset + width


def parse_property_descriptors(data):
    """GetAllDevicePropertyInfo: an 8-byte header, then back-to-back descriptors."""
    descriptors = {}
    offset = 8
    while offset + 6 <= len(data):
        code, data_type = struct.unpack("<HH", data[offset:offset + 4])
        get_set, enabled = data[offset + 4], data[offset + 5]
        offset += 6
        default, offset = property_value(data, offset, data_type)
        current, offset = property_value(data, offset, data_type)
        form = data[offset]
        offset += 1
        if form == 1:
            for _ in range(3):
                _, offset = property_value(data, offset, data_type)
        elif form == 2:
            for _ in range(2):
                count = struct.unpack("<H", data[offset:offset + 2])[0]
                offset += 2
                for _ in range(count):
                    _, offset = property_value(data, offset, data_type)
        descriptors[code] = dict(type=data_type, get_set=get_set, enabled=enabled,
                                 default=default, current=current)
    return descriptors


def describe(code, label, kind, item):
    current = item["current"]
    if kind == "f" and isinstance(current, int):
        shown = f"f/{current / 100:g}"
    elif kind == "mm" and isinstance(current, int):
        shown = f"{current / 100:g} mm"
    elif kind == "percent" and isinstance(current, int):
        shown = f"{current}%"
    elif kind == "ev" and isinstance(current, int):
        shown = f"{current / 1000:+g} EV"
    elif kind == "shutter_std" and isinstance(current, int):
        shown = f"{current / 10000:g} s"
    elif kind == "shutter_vendor" and isinstance(current, int) and current:
        # Sony packs a shutter time as numerator high, denominator low.
        shown = f"{current >> 16}/{current & 0xFFFF} s"
    elif kind == "handle" and isinstance(current, int):
        shown = f"0x{current:08X}" if current else "none"
    else:
        shown = str(current)
    raw = ""
    widths = {1: 1, 2: 1, 3: 2, 4: 2, 5: 4, 6: 4, 7: 8, 8: 8}
    data_type = item["type"]
    if isinstance(current, int) and data_type in widths:
        mask = (1 << (8 * widths[data_type])) - 1
        raw = f"  raw=0x{current & mask:X}"
    suffix = f"  [getSet={item['get_set']} enabled={item['enabled']}]" if item["get_set"] else "  (read-only)"
    return f"0x{code:04X} {label:22} = {shown}{raw}{suffix}"


def read_properties(camera):
    data, code = camera.send(GET_ALL_DEVICE_PROPERTY_INFO)
    if code != OK:
        log("fail", f"GetAllDevicePropertyInfo answered 0x{code:04X}")
        return {}
    descriptors = parse_property_descriptors(data)
    log("ok", f"read {len(descriptors)} properties ({len(data)} bytes)")
    for number, label, kind in PROPERTIES:
        item = descriptors.get(number)
        if item:
            log("prop", describe(number, label, kind, item))
    covered = {number for number, _, _ in PROPERTIES}
    others = sorted(code for code in descriptors if code not in covered)
    log("info", f"{len(others)} other property codes: "
                + ", ".join(f"0x{code:04X}" for code in others))
    return descriptors


def sony_handshake(camera):
    data, code = camera.send(GET_DEVICE_INFO)
    if code != OK:
        raise RuntimeError(f"GetDeviceInfo answered 0x{code:04X}")
    maker, model, version, serial = parse_device_info(data)
    log("ok", f"device info: {maker or 'unknown'} {model or 'unknown model'}, "
              f"firmware {version or 'unknown'}, serial {serial or 'unknown'}")

    _, code = camera.send(SDIO_CONNECT, params=(1, 0, 0))
    if code == SESSION_NOT_OPEN:
        log("warn", "body has no open session; opening one")
        _, code = camera.send(OPEN_SESSION, params=(1,))
        log("info", f"OpenSession answered 0x{code:04X}")
        _, code = camera.send(SDIO_CONNECT, params=(1, 0, 0))
    log("ok" if code == OK else "warn", f"SDIOConnect 1 answered 0x{code:04X}")

    _, code = camera.send(SDIO_CONNECT, params=(2, 0, 0))
    log("ok" if code == OK else "warn", f"SDIOConnect 2 answered 0x{code:04X}")
    camera.send(GET_DEVICE_INFO)

    extended = None
    for modern in (True, False):
        for _ in range(2):
            params = [0x12C] + ([1] if modern else [])
            data, code = camera.send(GET_EXTENDED_DEVICE_INFO, params=params)
            if code == OK and len(data) >= 6:
                extended = data
                break
            time.sleep(0.3)
        if extended:
            break
    if extended:
        log("ok", f"extended device info: protocol {struct.unpack('<H', extended[:2])[0]}, "
                  f"{struct.unpack('<I', extended[2:6])[0]} property codes")
    else:
        log("warn", "extended device info did not answer")

    _, code = camera.send(SDIO_CONNECT, params=(3, 0, 0))
    log("ok" if code == OK else "warn", f"SDIOConnect 3 answered 0x{code:04X}")


# --- control ----------------------------------------------------------------

def set_property(camera, code, value, descriptors):
    item = descriptors.get(code)
    if not item:
        log("fail", f"property 0x{code:04X} is not in the body's list")
        return False
    width = {1: 1, 2: 1, 3: 2, 4: 2, 5: 4, 6: 4, 7: 8, 8: 8}[item["type"]]
    _, response = camera.send(SET_DEVICE_PROPERTY_VALUE, params=(code,),
                              out_data=int(value).to_bytes(width, "little"))
    log("ok" if response == OK else "warn",
        f"set 0x{code:04X} {item['current']} -> {value} answered 0x{response:04X}")
    # The body acknowledges before it applies the value, so poll instead of
    # reading once: Compositor's driver does the same with 12 attempts.
    read_back = item["current"]
    for attempt in range(12):
        time.sleep(0.25 if attempt else 0.5)
        now = parse_property_descriptors(camera.send(GET_ALL_DEVICE_PROPERTY_INFO)[0])
        read_back = now.get(code, {}).get("current")
        if read_back == value:
            break
    log("ok" if read_back == value else "warn",
        f"read back 0x{code:04X} = {read_back} after {attempt + 1} read(s)")
    return read_back == value


def focus_test(camera):
    """S1 half press runs AF; the release ends it. No photo is taken."""
    _, code = camera.send(CONTROL_DEVICE, params=(SHUTTER_HALF,), out_data=PRESSED, timeout=6.0)
    log("ok" if code == OK else "warn", f"S1 half press answered 0x{code:04X}")
    started = time.monotonic()
    while time.monotonic() - started < 3.0:
        camera.drain_events(0.1)
        time.sleep(0.1)
    _, code = camera.send(CONTROL_DEVICE, params=(SHUTTER_HALF,), out_data=RELEASED, timeout=6.0)
    log("ok" if code == OK else "warn", f"S1 release answered 0x{code:04X}")
    acquired = [event for event in camera.events_seen if event[0] == 0xC20C]
    log("ok" if acquired else "warn",
        f"0xC20C (focus/charge lamp state) events: {len(acquired)}")


def capture(camera):
    for name, control in (("S1 half press", SHUTTER_HALF), ("S2 full press", SHUTTER_FULL)):
        _, code = camera.send(CONTROL_DEVICE, params=(control,), out_data=PRESSED, timeout=6.0)
        log("ok" if code == OK else "warn", f"{name} answered 0x{code:04X}")
        time.sleep(0.4)
    time.sleep(0.8)
    for name, control in (("S2 release", SHUTTER_FULL), ("S1 release", SHUTTER_HALF)):
        _, code = camera.send(CONTROL_DEVICE, params=(control,), out_data=RELEASED, timeout=6.0)
        log("ok" if code == OK else "warn", f"{name} answered 0x{code:04X}")
    camera.drain_events(0.3)


# --- contents transfer ------------------------------------------------------

def u32_array(data):
    """A PTP array reply: a 32-bit count followed by that many 32-bit values."""
    if len(data) < 4:
        return []
    count = struct.unpack("<I", data[:4])[0]
    values, offset = [], 4
    while len(values) < count and offset + 4 <= len(data):
        values.append(struct.unpack("<I", data[offset:offset + 4])[0])
        offset += 4
    return values


def object_name(data):
    """The filename field of a standard PTP ObjectInfo dataset."""
    if len(data) < 49:
        return "", 0
    size = struct.unpack("<I", data[8:12])[0]
    length = data[48]
    if length == 0:
        return "", size
    raw = data[49:49 + (length - 1) * 2]
    try:
        name = raw.decode("utf-16-le")
    except UnicodeDecodeError:
        name = ""
    return name, size


def read_handles(camera):
    """Storage IDs, then every object handle. A body in PC Remote mode hides the
    card until contents-transfer mode is on, and answers 0x2013 until then."""
    storages, code = camera.send(GET_STORAGE_IDS, timeout=6.0)
    log("ok" if code == OK else "warn", f"GetStorageIDs answered 0x{code:04X}")
    ids = u32_array(storages) if code == OK else []
    if not ids:
        ids = [ALL_STORAGES]
    handles = []
    for storage in ids:
        data, code = camera.send(GET_OBJECT_HANDLES, params=(storage, 0, 0), timeout=8.0)
        log("ok" if code == OK else "warn",
            f"GetObjectHandles(0x{storage:08X}) answered 0x{code:04X}")
        if code == ACCESS_DENIED:
            log("info", "storage denied; turning contents transfer mode on")
            _, mode = camera.send(SET_CONTENTS_TRANSFER_MODE, params=(2, 1, 0), timeout=6.0)
            log("ok" if mode == OK else "warn",
                f"SetContentsTransferMode answered 0x{mode:04X}")
            data, code = camera.send(GET_OBJECT_HANDLES, params=(storage, 0, 0), timeout=8.0)
            log("ok" if code == OK else "warn",
                f"GetObjectHandles retry answered 0x{code:04X}")
        if code == OK:
            handles.extend(u32_array(data))
    return handles


def contents_test(camera, save_dir=None):
    """Shoot once, then find the new object by listing the card, the way a
    contents-transfer body publishes a shot that 0xD215 never names."""
    before = read_handles(camera)
    log("info", f"{len(before)} object handles before the shot")
    capture(camera)
    deadline = time.monotonic() + 12.0
    newest = None
    while time.monotonic() < deadline:
        current = read_handles(camera)
        fresh = [handle for handle in current if handle not in before]
        if fresh:
            newest = fresh[-1]
            break
        time.sleep(0.4)
    if newest is None:
        log("fail", "no new object handle appeared within 12 s")
        return 1
    log("ok", f"new object handle 0x{newest:08X}")
    info, code = camera.send(GET_OBJECT_INFO, params=(newest,), timeout=8.0)
    name, size = object_name(info)
    log("ok" if code == OK else "warn",
        f"GetObjectInfo answered 0x{code:04X}: {name!r} {size} bytes")
    data, code = camera.send(GET_OBJECT, params=(newest,), timeout=30.0)
    log("ok" if code == OK else "warn",
        f"GetObject answered 0x{code:04X}, {len(data)} bytes")
    if code == OK and save_dir:
        path = f"{save_dir}/{name or f'object-{newest:08X}.jpg'}"
        with open(path, "wb") as handle:
            handle.write(data)
        log("ok", f"saved {path}")
    return 0 if code == OK else 1


# --- live view --------------------------------------------------------------

def extract_jpeg(frame_bytes):
    """A live view reply is the JPEG's offset and length, then the data, padded
    past its own end marker."""
    if len(frame_bytes) < 8:
        return None
    offset, length = struct.unpack("<II", frame_bytes[:8])
    if length <= 2 or offset > len(frame_bytes) or length > len(frame_bytes) - offset:
        return None
    jpeg = frame_bytes[offset:offset + length]
    end = jpeg.rfind(b"\xff\xd9")
    return jpeg[:end + 2] if end >= 0 else jpeg


def live_view(camera, seconds, save_dir):
    started = time.monotonic()
    frames, total, saved, size = 0, 0, None, 0
    while time.monotonic() - started < seconds:
        data, code = camera.send(GET_OBJECT, params=(LIVE_VIEW_HANDLE,), timeout=5.0)
        if code != OK:
            log("warn", f"live view frame answered 0x{code:04X}")
            time.sleep(0.2)
            continue
        jpeg = extract_jpeg(data)
        if not jpeg:
            log("warn", f"live view frame of {len(data)} bytes had no JPEG")
            time.sleep(0.2)
            continue
        frames += 1
        total += len(jpeg)
        size = len(jpeg)
        if save_dir and frames % 10 == 1:
            saved = f"{save_dir}/live-view-{frames:04d}.jpg"
            with open(saved, "wb") as handle:
                handle.write(jpeg)
        camera.drain_events(0)
    elapsed = max(time.monotonic() - started, 1e-6)
    log("ok" if frames else "fail",
        f"live view: {frames} frames in {elapsed:.1f}s ({frames / elapsed:.1f} fps), "
        f"{total} JPEG bytes, last JPEG {size} bytes")
    if saved:
        log("info", f"first saved frame {saved}")
    return frames


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--host", default="192.168.31.32")
    parser.add_argument("--port", type=int, default=15740)
    parser.add_argument("--name",
                        default=f"photocraft@{socket.gethostname().split('.')[0].lower()}.local")
    parser.add_argument("--live-view", type=float, default=5.0,
                        help="seconds of live view; 0 skips it")
    parser.add_argument("--save-dir", default=None, help="where to write live view frames")
    parser.add_argument("--set", action="append", default=[], metavar="CODE=VALUE",
                        help="write a property and read it back, e.g. --set 0xD21E=800")
    parser.add_argument("--focus", action="store_true",
                        help="S1 half press and release: proves the data-out phase without a shot")
    parser.add_argument("--capture", action="store_true", help="press the shutter once")
    parser.add_argument("--contents", action="store_true",
                        help="shoot and fetch the new object through storage/object listing")
    args = parser.parse_args()

    camera = Camera(args.host, args.port, args.name)
    try:
        camera.connect()
        sony_handshake(camera)
        descriptors = read_properties(camera)
        for assignment in args.set:
            code_text, _, value_text = assignment.partition("=")
            set_property(camera, int(code_text, 0), int(value_text, 0), descriptors)
        if args.live_view > 0:
            live_view(camera, args.live_view, args.save_dir)
        if args.focus:
            focus_test(camera)
        if args.contents:
            if contents_test(camera, args.save_dir):
                return 1
        if args.capture:
            capture(camera)
            time.sleep(1.0)
            read_properties(camera)
        log("ok", "probe finished")
        return 0
    except Exception as error:  # noqa: BLE001 - the probe reports instead of raising
        log("fail", f"{type(error).__name__}: {error}")
        return 1
    finally:
        camera.close()


if __name__ == "__main__":
    sys.exit(main())
