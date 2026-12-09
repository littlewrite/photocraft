# macOS Camera destination

The macOS Home rail has **Home**, **Learn**, and **Camera**. Camera opens a
dedicated workspace based on the desktop product prototype in
`docs/mobile/prototypes/product/index.html`. The File menu's
**Sony Camera (Wi-Fi)…** command opens the same destination and shares its
connection; it does not open another window. Navigating between Home, Camera,
and the document workspace preserves documents.

## Trying the local build

```sh
cargo build -p photocraft
./target/debug/photocraft
```

Open **Camera**, enable PC Remote on the camera, and connect the Mac to the
camera's Wi-Fi or the same local network. Allow local network access if macOS
asks. The page searches for Sony DigitalImaging SSDP advertisements when first
opened; **Refresh** repeats the search. Only responding devices are listed.
Device names come from their HTTP description when available; otherwise the
entry uses a generic Sony camera label and the responding IP address.

Choose **Connect**, or use **Manual connection** with the address shown on the
camera. The default PTP/IP port is 15740. Discovery is a candidate list;
connection is reported only after the existing Sony tether handshake succeeds.
An empty search can also mean multicast is blocked or the camera does not
advertise this service, so manual entry remains available.

## Desktop monitor layout

The workspace has a source and connection sidebar, a central capture review
area, and a right inspector. The center is reserved for captured photos and the
session filmstrip; it is not the live preview. Until capture and file retrieval
are connected, these areas show an explicit empty state, and capture, focus,
and batch actions remain disabled. The capture toolbar stays at the bottom of
the central area.

The right inspector puts shutter, aperture, ISO, and exposure compensation first,
followed by the live preview and camera/overlay options. **Camera details** opens
a menu containing only information returned by the camera. **Enlarge** temporarily
shows an available live frame in the center; **Return to captures** restores the
capture review. Grid is available; histogram, peaking, zebra, and LUT are disabled
with an explanation because these overlays are not implemented here.

**Find cameras** opens discovery inside this workspace and retains the existing
connection and preview. **Continue monitoring** returns to the monitor. A failed
preview stays in the monitor with its error and a recovery action rather than
silently returning to discovery.

## Monitor and session rules

- Successful connection displays the model and shutter, aperture, and ISO values
  returned by the camera. These values are a snapshot taken on connection.
- Connecting enables **Continuous preview** and requests an initial frame.
  Subsequent frames are requested sequentially. **Read Preview Frame** starts
  a manual request when the worker is ready. Timing includes camera and network
  latency; no frame rate is promised.
- Sony preview replies `0x2009` and `0x200F` keep the connection open while
  the live-view object becomes available. Each completed reply schedules another
  request after 100 ms, up to 120 polls. If preview remains unavailable, automatic
  polling stops and **Read Preview Frame** starts a fresh bounded attempt. Other
  protocol errors and transport failures remain errors.
- At most one preview request can be in flight. Leaving the Camera page or
  opening discovery pauses repeated requests and retains the connection.
  Returning to the monitor resumes the selected preview mode.
- **Disconnect** and **Cancel connection** release the worker's request channel.
  The page waits for that worker to finish before allowing another connection;
  replies arriving after cancellation cannot restore the session or preview.
- Pairing identity is reused from the existing camera config directory.
- Search, connection, and preview failures are displayed on the page.

This destination currently supports the existing Sony Wi-Fi transport. USB,
Bonjour discovery, other camera brands, exposure writes, and shutter controls
are not implemented here. Hardware discovery, pairing, and a successful live
preview must be verified with a real camera; UI and parser tests do not establish
those capabilities on a particular camera model.

## Handshake diagnostics

Extended device info carries a 16-bit protocol version followed by two lists
with **32-bit counts** and 16-bit codes. Reading those counts as 16 bits rejects
a valid reply and repeats the extension negotiation. Each SDIO phase and the
intermediate device-info response must succeed before the next phase; missing
or malformed extended info stops the handshake with its own error.

On December 7, 2026, the read-only Python probe completed all three phases and
read 93 properties from a ZV-E10 (firmware 2.00), using the macOS app's saved
client identity and name. Regression tests cover the corrected list encoding,
truncated and oversized data, rejected phases, and an extension response that
must not advance to phase three. The native app was rebuilt with this fix.
Later read-only checks completed all three phases again, but property-response
latency varied: one response
arrived after about 8.15 seconds, while another request exceeded 20 seconds.
The native transport now gives socket reads a 20-second budget, separate from
the 8-second connect and write budgets. This accommodates the observed late
reply; it does not establish that every camera response will arrive in time.

An earlier native attempt failed before any protocol exchange: discovery
reported `No route to host`, and TCP connect reported `Host is down`. At 19:11
China time on December 7, the network was reachable again: the native app
completed its handshake and read 93 properties. Its first preview transaction
then returned `0x200F`, which the old worker treated as fatal and disconnected.

The worker now distinguishes completed preview-not-ready responses from failed
transactions, preserving the session for bounded polling and manual retry.
Regression tests verify that `0x2009` and `0x200F` consume their complete
responses, the next frame transaction stays aligned, retries stop at the bound,
and late replies cannot restore a cancelled session. A successfully decoded
native preview still requires hardware verification with this build.

## Collecting a connection trace

The app writes to
`~/Library/Application Support/Photocraft/logs/photocraft.log` and rotates
previous logs on startup. Launch the local bundle with camera diagnostics:

```sh
open --env 'RUST_LOG=warn,photocraft_camera=info' ./target/debug/PhotoCraft.app
```

Quit an already running instance first so the new process receives that
logging filter. An inherited `RUST_LOG=warn` suppresses camera progress entries.

The `photocraft_camera` target records discovery results, TCP channel setup,
operation codes, transaction IDs, response codes, elapsed times, and the first
successfully decoded preview's dimensions. Normal repeated preview requests
are omitted to limit log volume; their errors are retained. Pairing identities,
serial numbers, endpoint addresses, raw device packets, and image bytes are
not recorded by these diagnostics. A `handshake complete` entry confirms that
the native open operation read properties; `first preview decoded` confirms
that an actual image reached the native decoder.

At 20:32 China time on December 7, the native app again completed the handshake
and read 93 properties. Its first `0x1009` preview transaction timed out after
about 34 seconds. This was a transport timeout, not a completed preview-not-ready
response, so the worker correctly reported a failed session. The desktop layout
changes do not establish that native live preview succeeds on this camera.

The rebuilt desktop workspace was opened and checked on December 7. Discovery
reported no route to the camera network; a subsequent manual TCP connection
timed out before the handshake. The monitor remained visible with its error.
Layout tests cover three window sizes, the empty preview reserving space above
its controls, session preservation during discovery, and recovery after failure.
