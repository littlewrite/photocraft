# Android interactive performance baseline

Measured on December 6, 2026, on the `Pixel_10` AVD (Android 17, API 37,
arm64) with a 6000×4000 single-raster JPEG, a Debug APK, a release Rust engine
and GLES through ANGLE/SwiftShader. Use the same image and graphics backend
for emulator comparisons. Record the device and backend for physical runs.

## Brightness and contrast

Three one-second brightness drags on the same image produced these timings.

| Stage | Before | After |
|---|---:|---:|
| CPU preview composite | 1,608–2,320 ms on the UI thread | 29 ms for the first build. Cache hits took 6–34 ms, median 7.5 ms |
| Preview request through texture upload | Unmeasured | Median 23 ms, p95 53 ms (29 uploads) |
| Present call | Unmeasured for this comparison | 5–37 ms (29 calls) |
| Choreographer skip warnings during the tested flow | 7, largest warning reported 166 skipped frames | 0 |

Request-to-upload excludes input throttling and display presentation. Count
skip warnings as evidence of long stalls. Use frame timing for a jank rate.

The Android UI sends throttled parameter edits and flushes the last value at
release. Rust takes an immutable document snapshot, downsamples eligible raster
inputs, and caches them by document, size, scale, layer and pixel generation.
A worker composites the reduced inputs and drops superseded results. The surface
thread checks the request again before uploading. The original document remains
available at full resolution for export. Complex documents and other adjustment
types can still use the regular compositor.

Verify that three brightness drags undo one at a time. For the Android end
callback regression, run two short contrast drags about 200 ms apart. Undo
twice and redo twice. The canvas must return to the corresponding edit at each
step and the last redo must reproduce the released value.

## Rotate, flip and toggle the Transform panel

The December 6 screen recording ends at the Android launcher. At 20:22:25
local time, `lmkd` killed the foreground process while the device had only
576 KiB of swap free. `dumpsys activity exit-info` records `LOW_MEMORY`.
The last logged transform took 711 ms, proxy build took 1,219 ms, and
Choreographer reported 140 skipped frames. The recording alone cannot pin the
memory failure on one direction of flip.

On a fresh document, alternate left 90°, right 90°, horizontal flip and
vertical flip twice, allowing the preview to settle between each tap. Use the
same JPEG, selected raster and graphics backend. The fixed build keeps a
larger surface because the panel no longer takes space from the canvas.

| Stage | Old build | Fixed build |
|---|---:|---:|
| Full-resolution edit command | Median 166 ms (134–228 ms) | Median 107 ms (98–120 ms) |
| CPU preview build | Median 860 ms (772–987 ms), on UI thread | Median 7.5 ms (6–9 ms), on worker |
| Reduced-preview request through texture upload | — | Median 23.5 ms (18–35 ms) |
| Edit command start through present return | Median 1,123 ms (958–1,211 ms) | Median 167 ms (145–222 ms) |
| Choreographer skip warnings during eight transforms | 8 warnings of 55–68 skipped frames each | 0 warnings |
| PSS after the eighth tap | 1,066 MiB | 708 MiB |
| Device free swap, start to eighth tap | 813 → 142 MiB | 762 → 682 MiB |

The command-to-present interval uses the app logs and ends when `present`
returns. Display scanout and touch dispatch are outside this measurement.
After the eight paired transforms, undo changed the visible canvas and redo
reproduced its pixels. Another 16 rapid taps completed in the same process.
The last sample was 711 MiB PSS with 704 MiB device free swap and there was no
new process exit. In this rapid run the full-resolution commands still took
98–374 ms and occupied the UI thread.

The Android host now keeps the last frame while a worker renders the new
raster preview. It crops the sampling work to the document, including when a
rectangular layer rotates beyond the document. The regular compositor is still
used for documents outside the reduced renderer's supported subset. The
original edit and history remain full-resolution. The Android editor uses a
320 MiB document and History allowance with desktop scratch spilling disabled.
This trims old undo steps when the unique tiles exceed the budget. On this
fixture the document and history reached about 288–294 MiB under repeated
transforms. This budget applies to document and history tiles. The renderer,
allocators and runtime contribute additional memory to the process.

The tool panel now overlays the canvas. Tool visibility does not change the
surface size. On the Pixel_10 portrait AVD, the canvas stayed at 1080×1894.
The 1080×850 screenshot crop above the panel matched pixel for pixel with the
panel open and closed.

Capture the Android trace with `perfetto` and the app enabled in atrace. The
Rust marks include `PC edit.transform`, `PC preview compose`,
`PC preview upload`, `PC present proxy`, `PC full proxy build` and
`PC surface reconfigure`. For memory and process exits, capture
`adb shell dumpsys meminfo dev.photocraft.mobile`, `adb shell cat /proc/meminfo`,
`adb shell dumpsys activity exit-info dev.photocraft.mobile`, and `adb logcat -b all`.
For this session the traces, logcat and screenshots are in `/tmp/pc-transform/`.

## Earlier probes and remaining stalls

The following are individual probes on the original APK and the same AVD. Select the
background pixel layer when testing photo rotation. Rotating a type layer
measures a different workload. The repeated open below shows the run-to-run
variation on the emulator.

| UI action | Observed stages |
|---|---|
| Transform → rotate the photo right 90° | `edit.transform` 148 ms, synchronous 1024×683 proxy build 1,109 ms, present 79 ms. Choreographer logged 92 skipped frames. |
| Text → enter a caption → Create text layer → Close | `type.create` 28 ms. On return, surface attach was followed by a 930 ms 2048×1365 proxy rebuild and a 45 ms present. |
| Library → open the 24 MP JPEG | Import 106 ms, synchronous first proxy build 1,154 ms, present 17 ms. Choreographer logged 83 skipped frames. On a second open, import took 295 ms and the proxy took 2,565 ms. |
| Library → Continue editing after the preview is valid | The reattached surface reused the existing proxy. Present took 12 ms. |

On the fixed APK, adding text in the same document took 17 ms. Opening the
text page detached the surface. Closing it reattached the surface. The
synchronous 2048×1365 proxy rebuild on return took 1,961 ms and present took
70 ms. A fresh import on the fixed APK took 198 ms and its initial proxy
build took 1,010 ms.

Separate the edit or import from first-frame work. Move the navigation proxy
rebuild to a worker and give import a background decode path. Check that
opening two photos in succession never displays an older request's result.
Test whether the text panel can keep its canvas mounted and measure the return
both with and without a text edit. Run these UI flows on a physical Android device before setting release targets.

## December 7: worker previews, async transforms, mounted panels

The same Pixel_10 AVD, 24 MP JPEG, debug APK and release Rust engine. This round
removed the UI-thread waits found above.

| Stage | Before | Now |
|---|---:|---:|
| Open: decode on the calling thread | 106–198 ms | 0 ms to dispatch; the engine worker decodes and installs the document (~157 ms for this JPEG) |
| Open: first preview composite | 1,002–1,154 ms, UI thread | 29–48 ms on the preview worker |
| Open: preview upload and present | 17–79 ms | 3–16 ms upload, 30–57 ms present |
| Rotate or flip: dispatch on the UI thread | 107–166 ms full-resolution warp | 0–2 ms |
| Rotate or flip: full-resolution warp | on the UI thread | 89–140 ms on the editor command worker |
| Apply the finished job | — | 3–26 ms on the UI thread |
| Reduced preview after the edit | 772–987 ms, UI thread | 25–38 ms on the worker, 14–55 ms upload |
| Text page open | surface detached | surface and proxy stay mounted |
| Text: `type.create` | 17–28 ms | 3–179 ms, depending on layer content; unchanged code path |
| Text: preview built before returning | 1,961 ms on return | 33 ms on the worker while the panel covers the canvas |
| Text: close | reattach plus 1,961 ms rebuild | no engine work; the valid proxy is shown |

The preview worker already supported reduced raster input; this round routes the
first open and the post-edit preview through it instead of the synchronous
proxy build. Transform jobs compute pixels from an immutable snapshot on a
worker and the UI polls for the result. The 90° and flip maps take the existing
orthogonal warp, which now copies encoded pixels instead of round tripping them
through `f32`; that cut the 24 MP warp from about 417 ms to 89–140 ms on
SwiftShader. Text and AI panels now cover the mounted canvas (rule 77) instead
of replacing it, so closing them no longer reattaches the surface or rebuilds a
proxy.

Still open on this configuration:

- The finished transform job is applied on the UI thread (3–26 ms), and the
  preview upload and present run there too.
- These are software-GPU emulator numbers. Repeat the flows on a physical
  Android device and with a release APK before quoting frame times.

The library tap now starts an engine open job: the tap returns in 0 ms, the
worker decodes and installs the 24 MP JPEG in about 157 ms, and the editor then
shows the reduced preview (33 ms build, 7 ms upload, 30 ms present on the host
GPU). Log lines `import dispatch`, `import applied job` and the reduced-preview
line carry these numbers.

### December 7 review run

The installed debug APK on the Pixel_10 AVD (`-gpu host`) opened the
6000×4000 photo from the app's library. Import dispatch took 0 ms and the first
preview took 40 ms on the worker. Eight alternating quarter turns and flips
dispatched in 0–3 ms and applied on the UI thread in 2–4 ms. The worker built
each edit preview in 8–16 ms, with 17–28 ms from request to upload. There was
no new process exit. Undo changed the image; after redo and return to the
navigation preview resolution, the canvas crop matched the original paired
transform starting image pixel for pixel. Three brightness drags produced
three undo steps and three redo steps. A separate brightness drag also
matched its committed canvas pixels after undo and redo at the same preview
resolution. This run used an emulator and one single-raster photo.

Two hold-to-compare cases need regression coverage. The compare snapshot uses
the oldest retained history state, which can advance when the history budget
trims it. Releasing compare before its frame arrives can also leave a pending
compare frame in the slot that the normal preview poll reads. The Android
system file picker still imports through a synchronous file descriptor path;
the app-library timing above covers the worker-backed entry point.

### The emulator's GPU mode is part of the measurement

The runs above were launched with `-gpu swiftshader_indirect`, which makes
ANGLE translate GLES to Vulkan and run it on SwiftShader (CPU). On this Mac,
relaunching the same AVD with `-gpu host` reports
`adapter=Android Emulator OpenGL ES Translator (Apple M4)` with `backend=Gl`
(ANGLE over Metal). On that configuration, with the same APK and document:

| Stage | SwiftShader | Host GPU |
|---|---:|---:|
| Preview upload | 14–55 ms | 1–7 ms |
| Present proxy (1080×1894) | 37–137 ms | 5–15 ms |
| Reduced preview build | 25–48 ms | 12–32 ms (CPU, unchanged) |
| 24 MP orthogonal warp | 89–140 ms | ~113 ms (CPU, unchanged) |
| Import decode | 93–117 ms | 156 ms (CPU, unchanged) |

Only the GPU-bound stages change; the remaining cost is CPU work. Always
record the launch's `-gpu` mode with frame timings, and do not compare runs
made with different modes.

### Rendering options for real devices

- **SurfaceView instead of TextureView.** The Android host composites the
  canvas through a TextureView, so every frame is copied into the view's
  RenderNode and then composited again by SurfaceFlinger. A SurfaceView hands
  its buffer to SurfaceFlinger directly and can reach a hardware overlay,
  removing one full-screen copy. It complicates z-order with the SwiftUI
  overlay, clipping and screenshots, so it is a host-level change worth doing
  only if present or power stays visible on a physical device.
- **Keep the surface in hardware Vulkan on devices.** `pc_engine_attach`
  already requests Vulkan and GL; a real phone selects Vulkan. The emulator's
  host mode selects GL/ANGLE because its guest Vulkan cannot reach the host
  the same way. Log `pc_engine_backend` and the adapter name with any device
  result.
- **Adaptive render resolution.** Present cost scales with surface pixels. If
  a high-DPI phone shows a slow present at fit-to-window, cap the interaction
  surface buffer (for example a 1280 long edge) and restore it at rest. Keep
  zoomed editing at full density; this is a quality trade, not a default.
- **Software-renderer fallback.** A device whose adapter name contains
  `SwiftShader` can lower the preview edge and surface buffer behind a debug
  preference. Do not make this the shipped default: the same path would hide
  real GPU regressions.
- **Do not chase the emulator.** SwiftShader numbers bound the worst case,
  but product work should target the CPU stages (decode, preview build, warp)
  and any remaining main-thread waits.
