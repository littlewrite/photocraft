# S1 — iOS vertical slice

Status: DONE for canvas, C ABI, document open, edit and undo on the iPad simulator
Owner: Codex
Timebox: 2026-12-04 first pass
Gate: G2 — iOS canvas (first slice)

## Question

Can a native SwiftUI screen host a `CAMetalLayer` that Rust drives through `wgpu`,
open a real `.pcraft` from the app bundle, and run an edit and undo through the
same C ABI the Android slice uses?

This pass answers the canvas, language boundary and edit path. Platform leaves
(Vision/Core ML, `UIDocumentPicker`, Chinese IME, Pencil) remain G2 tasks.

## Hypothesis

- A `UIViewRepresentable` whose `layerClass` is `CAMetalLayer` can hand Rust a
  `UIView` pointer that `wgpu` turns into a Metal surface (`UiKitWindowHandle`).
- The same `pc_engine_*` C ABI compiles and links unchanged for
  `aarch64-apple-ios-sim`; only the surface handle differs.
- SwiftUI is native on iOS, so no CrossSwift runtime is involved. The shared unit
  is the source and the ABI, not a compatibility layer.

## Method

- Device: `Compositor iPad Tests`, iPad Pro 13-inch, iOS 18.5 simulator.
- Swift 6.4.2 toolchain, iOS 18.5 simulator SDK, `swiftc` only — no Xcode
  project; `build.sh` assembles `PhotoCraftDemo.app` and ad-hoc signs it.
- Rust: `mobile/spike/ffi`, target `aarch64-apple-ios-sim`, release profile,
  static library `libphotocraft_mobile_ffi.a`.
- App: `mobile/spike/ios/Sources/PhotoCraftIOSDemo.swift`, one Swift file.

Build and run:

```bash
cargo build --release --target aarch64-apple-ios-sim \
  --manifest-path mobile/spike/ffi/Cargo.toml

cd mobile/spike/ios && ./build.sh

UDID=0888CF12-7020-4A20-84F5-DA2E3D94DEE8
xcrun simctl install $UDID build/PhotoCraftDemo.app
xcrun simctl launch $UDID dev.photocraft.iosspike
```

The demo also accepts `PC_SPIKE_ACTION=open|flow`; the flow opens
`red.pcraft`, runs `brightnessContrast -40`, `edit.undo`, `edit.redo` with one
second between steps so a host can screenshot each state. This exists for
reproducible verification, not as product behavior.

## Result

Pass for the canvas, ABI, open/edit/undo slice.

- Surface: `attached 2016x2343 format=Bgra8Unorm adapter=Apple iOS simulator GPU
  backend=Metal`. The view is 1008×1171.5 points at 2×; wgpu receives device
  pixels.
- A fresh 1024×768 document renders `#3366cc` as exactly `(51, 102, 204)` at the
  canvas center. The document rect is 2016×1512 device pixels — exactly 4:3,
  centered horizontally, with black bars above and below. No stale frame.
- `pc_engine_open_pcraft_path` opens the bundled `Triangle.pcraft` (800×600):
  white background and red triangle, 62,844 strong red pixels. The document
  rect is again exactly 2016×1512.
- The same loader opens `Red.pcraft` (400×300): solid `(230, 26, 26)`.
- `image.adjustments.brightnessContrast {"brightness":-40}` through
  `pc_engine_execute` returns `{"ok":true,"result":null}` and changes the center
  pixel to `(201, 20, 20)`.
- `edit.undo` returns `{"ok":true,"result":true}` and restores `(230, 26, 26)`.
- `edit.redo` returns `{"ok":true,"result":true}` and reapplies `(201, 20, 20)`.
- The frame path is the same zero-readback sink as Android: `Compositor::render`
  blits each `ChunkOut` into the Metal surface and presents. No `render_to_vec`
  on iOS.

A destructive pixel adjustment refuses when the active layer is a Shape layer
(`Triangle.pcraft` activates its shape layer): the engine returns
`active layer is a Shape layer, not a pixel layer`. That is correct command
behavior and the reason the edit flow uses `Red.pcraft`. A shape layer is still
fully visible through the compositor.

## Evidence

- `assets/S1-ios-document.png` — 1024×768 document, exact `(51,102,204)`, 4:3.
- `assets/S1-ios-pcraft-triangle.png` — `Triangle.pcraft` through the loader.
- `assets/S1-ios-open-red.png` — `Red.pcraft` open, `(230,26,26)`.
- `assets/S1-ios-adjust.png` — after brightness −40, `(201,20,20)`.
- `assets/S1-ios-undo.png` — after undo, `(230,26,26)`.
- `assets/S1-ios-redo.png` — after redo, `(201,20,20)`.
- Console log lines from `simctl launch --console-pty` show each command's JSON
  result and the attach line above.

## Pitfalls found

- **P-043** — a hand-assembled `.app` without `UIDeviceFamily` launches as a
  320×480 phone app on iPad; the canvas view and layer were sized from that.
- **P-044** — picking an sRGB surface format made wgpu encode linearized values
  again on present: `#3366cc` reached the screen as `(124,170,231)`. Prefer
  `Bgra8Unorm`/`Rgba8Unorm`; the display transform belongs to the presentation
  path, not a second encode in the compositor.
- **P-045** — `CAMetalLayer` needs `contentsScale` and the view needs
  `contentScaleFactor` set to `UIScreen.main.scale`, or the drawable is 1× and
  the frame is blurry upscaled.
- **P-051** — the first hand-built `.app` linked cargo's `cdylib`, whose install
  name is the absolute build directory; after `cargo clean` the bundle failed in
  `dyld`. `build.sh` now embeds the dylib in `Frameworks` and references it as
  `@rpath/libphotocraft_mobile_ffi.dylib`.

## Re-verification 2026-12-04 (after `cargo clean`)

The FFI was rebuilt from source (`3m18s`), the app rebuilt with `build.sh`, and
the flow re-run on the fixed iPad simulator:

```text
attached 2016x2343 format=Bgra8Unorm adapter=Apple iOS simulator GPU backend=Metal
open pcraft ok 400x300 name="Red" in 6 ms: .../PhotoCraftDemo.app/red.pcraft
image.adjustments.brightnessContrast ok in 5 ms
edit.undo ok in 0 ms: true
edit.redo ok in 0 ms: true
```

`otool -L` shows `@rpath/libphotocraft_mobile_ffi.dylib`; the app launches with the
cargo target directory absent. Screenshot center after redo: `(201,20,20)`.

## Decision

Pass. The C ABI and the compositor sink carry unchanged from Android to iOS; the
only platform-specific piece is the surface handle (`UiKitWindowHandle`) and the
`CAMetalLayer` host. Continue G2 with the platform leaves; do not reopen the
engine/UI split.

## Follow-ups

- S2-02: rotation, background/foreground and memory warning on iOS.
- S2-03: one Vision/Core ML result entering the engine as a job result.
- S2-04: `UIDocumentPicker` with security-scoped URLs.
- S2-05: Chinese IME through `UITextInput`.
- S2-06: PencilKit/touch input path.
