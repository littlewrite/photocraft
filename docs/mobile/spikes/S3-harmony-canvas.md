# S3 — HarmonyOS canvas spike

Status: DONE for the canvas, C ABI and engine; CrossSwift UI host still open
Owner: Codex
Timebox: 2026-12-04 first pass
Gate: G3 — HarmonyOS canvas

## Question

Can an ArkTS `XComponent` hand its `OHNativeWindow` to native code, and can the
Rust engine create a `wgpu` GLES surface on that window?

## Hypothesis

- `XComponent` with `libraryname: "entry"` loads a NAPI module and calls
  `OnSurfaceCreated` with a real `OHNativeWindow`.
- EGL from the OHOS sysroot can clear that window.
- `wgpu-hal` 30's GLES backend accepts `RawWindowHandle::OhosNdk`, so the same
  `pc_engine_attach` path can configure a surface and present engine chunks.

## Method

- DevEco Studio with HarmonyOS 26.0 SDK; device is the local
  `MateBook Pro` 2in1 emulator, HarmonyOS 6.1.0.115 (API 23), arm64-v8a.
- A minimal Stage-model HAP at `mobile/spike/harmony`: one page, one
  `XComponent({ id: "pcCanvas", type: "surface", libraryname: "entry" })`.
- `entry/src/main/cpp/xcomponent_clear.cpp`: NAPI module `entry` registers
  `OH_NativeXComponent_Callback`; on surface created it creates an EGL display,
  context and window surface, clears to `#3366cc`, and swaps.

Build and run:

```bash
export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk
export JAVA_HOME=/Applications/DevEco-Studio.app/Contents/jbr/Contents/Home
export PATH="/Applications/DevEco-Studio.app/Contents/tools/node/bin:/Applications/DevEco-Studio.app/Contents/tools/ohpm/bin:$JAVA_HOME/bin:$PATH"
ohpm install --all
node /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw.js \
  --mode module -p product=default assembleHap --no-daemon

HDC=/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc
$HDC -t 127.0.0.1:5557 install -r \
  entry/build/default/outputs/default/entry-default-unsigned.hap
$HDC -t 127.0.0.1:5557 shell aa start \
  -b dev.photocraft.harmonyspike -a EntryAbility
```

## Result

Pass for the canvas, C ABI and engine.

```text
I A00f00/PCXComponent: XComponent callbacks registered
I A00f00/PCXComponent: EGL 1.5 ready
I A00f00/PCXComponent: surface 2090x1240 cleared
```

Screenshot: 3120×2080, the XComponent canvas sampled
`(50,102,204)` after JPEG — the `#3366cc` clear color. The app stays alive.

Then the same `pc_engine_*` ABI was linked into the NAPI module
(`libphotocraft_mobile_ffi.so`, 52 MB stripped, inside the 53 MB HAP). The
surface callback calls attach → create → present:

```text
I A00f00/PCXComponent: XComponent callbacks registered
I A00f00/PCXComponent: pc_engine_attach -> 0
I A00f00/PCXComponent: pc_engine_create -> 0
I A00f00/PCXComponent: pc_engine_present -> 0
```

The frame is the real 1024×768 document: `#3366cc` at
`(50,102,204)` (JPEG), a 1650×1237 rectangle — exactly 4:3 — centered in the
window. No readback, no CPU composite.

The page creates the 1024×768 document on surface creation; three buttons are
wired through NAPI to `pc_engine_execute` + `pc_engine_present`:

| Step | Command | Center pixel |
|---|---|---|
| Open | `file.new 1024×768` (on surface creation) | `(50,102,204)` |
| Adjust | `brightnessContrast -40` | `(39,79,167)` |
| Undo | `edit.undo` | `(50,102,204)` |
| Redo | `edit.redo` | `(39,79,167)` |

Every command returned `{"ok":true,...}` and present returned 0.

Two platform traps surfaced immediately:

- **P-047** — `OH_NativeXComponent_Callback` must have static lifetime. A
  stack-local struct registers fine, then the first vsync jumps to `pc 0`; the
  crash report says `[OnSurfaceCreated] crash occured on callback` and
  `SIGSEGV @ 0x0`.
- **P-048** — a HAP whose `compatibleSdkVersion`/`targetSdkVersion` is
  `26.0.0` refuses to install on the API 23 emulator: `install failed due to
  older sdk version in the device`. Building with `6.1.0(23)` installs and runs
  (the compile SDK stays the installed 26).

## Evidence

- `assets/S3-harmony-clear.png` — EGL clear of the XComponent window.
- `assets/S3-harmony-document.png` — the engine document on the OHOS window.
- `assets/S3-harmony-adjust.png`, `S3-harmony-undo.png`, `S3-harmony-redo.png`
  — the three button states.
- `hilog -T PCXComponent` — attach/create/present and command JSON.

## Rust/wgpu

`rustup target add aarch64-unknown-linux-ohos` succeeds on Rust 1.100 (prebuilt
std). The FFI has an OHOS surface arm using
`RawWindowHandle::OhosNdk`/`OhosDisplayHandle` and `wgpu::Backends::GL`. The
whole engine + wgpu + C dependencies cross-compiled with the OHOS clang wrapper
(`.../native/llvm/bin/aarch64-unknown-linux-ohos-clang`).

Three build/runtime traps:

- **P-049** — a CMake `IMPORTED` library recorded its absolute host path in
  `DT_NEEDED`; `libentry.so` then failed to load silently and the XComponent
  stayed black. Link with `-L<dir> -lphotocraft_mobile_ffi` so the NEEDED entry
  is the soname, or give the .so a real SONAME.
- **P-050** — a plain ArkTS `import native from 'libentry.so'` runs `Init`
  without the XComponent object in `exports`; only the XComponent loader's call
  has it. Treat the first call as a plain module import, not an error.
- The Rust target reports OHOS as `target_env = "ohos"`, not
  `target_os = "ohos"`; `cfg(target_os = "ohos")` silently never matches and
  leaves the surface target undefined.

## Decision

Pass for the Harmony canvas and engine. ArkTS → NAPI → `OHNativeWindow` →
`wgpu` GLES → engine chunks works on the 2in1 emulator, with the same ABI and
the same document pixels as Android and iOS. Harmony is no longer a rendering
unknown.

The remaining Harmony-specific risk is the **CrossSwift UI host**: this slice
uses plain ArkTS + NAPI, not `SwiftUIHarmony`. CrossSwift's
`HarmonyRuntimeProbe` cannot build on this machine as-is because it needs
`dazzlabs/dazzui` and `nativeapi/bindings/swift` checkouts that are absent.
Treat that as the next Harmony task, not as a canvas risk.

## Follow-ups

- Check resize and background/foreground (S3-03); this pass only proves the
  first surface.
- Port the same NAPI/XComponent host behind `SwiftUIHarmony`, or prove the
  CrossSwift host in a smaller probe without DazzUI.
- Record HAP size, startup and crash logs (S3-06): the spike HAP is 53 MB, the
  FFI .so 52 MB stripped.
- One HMS ML Kit or MindSpore Lite result (S3-04).

## December 6, 2026 emulator retest

Built and installed the ArkTS HAP with the December 4 Rust FFI library on the
connected HarmonyOS 6.1.0.115 emulator (API 23). Attach, document creation and
first present returned 0. Tapping Adjust, Undo and Redo returned successful
command replies and presented blue, adjusted and restored pixels as expected.
The HAP exercises the native canvas and engine bridge. PhotoCraft still needs
an editor host wired to `SwiftUIHarmony` (or a product ArkTS shell), plus
lifecycle, photo selection, storage and text input verification.

## 1.1.0 editor slice

The ArkUI host now opens photos from the system gallery or file picker and
keeps the active document available when returning to Library. Layers,
transforms, text, brightness/contrast, and undo/redo use the same Rust engine
commands as the Android and iOS mobile editors. Transform targets the selected
layer, not the document bounds. Brightness/contrast targets a pixel layer and
commits on Apply. The synchronous proxy path still handles documents that the
reduced preview worker does not support.

The native canvas stays mounted under tool panels. The keyboard lifts only
the Text panel rather than shifting or resizing the page, so Add text layer
remains reachable. On the HarmonyOS 6.1.0.115 emulator, verified gallery and
file imports, all four layer transforms, undo/redo, a text layer added with
the keyboard showing, brightness on the pixel layer, and Library → Continue.
Screenshot regions outside the tools were unchanged across panel toggles and
keyboard appearance, and the surface did not reattach on those actions.

This HAP uses ArkUI and NAPI, not the CrossSwift Harmony host. It does not
establish full Android/iOS feature parity, physical-device performance, or
large-image stability. Project save/export and full lifecycle tests remain
out of scope for this slice.
