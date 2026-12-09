# S36 — General mobile batch processing

Date: 2026-12-06
Status: PARTIAL — initial export-copy slice implemented; product workflow remains open.

## Product decision

Batch processing applies ordinary photo adjustments to a selected group. White
balance, size, tone and exposure belong here; optional detection, liquify, repair
and masks may also be steps. A model is not required for ordinary adjustments.
Local results must be computed independently for each photo. Never reuse the
first photo's pixel mask on another photo.

The current product proposal is v4.1, awaiting review at
`docs/mobile/prototypes/product/index.html`. This spike records the implementation
slice against the earlier v3 direction; it does not establish v4.1 acceptance.

## Implemented slice

- iOS and Android share `BatchModels.swift`, `BatchController` and `BatchPanel`.
  The panel selects/excludes imported photos, adjusts exposure, hue, saturation
  and proportional size (1–100%), then opens successful exported copies.
- The native multi-document picker copies scoped inputs off the UI thread into
  app-owned storage. Selection is limited to 256 files. Android provider/name
  failures are reported per photo rather than abandoning the import callback.
- Rust `batch.start/state/cancel/release` adapts the existing registered
  `file.automate.batch`. A private worker session owns all image processing;
  the editor's thread-local session remains unchanged. Neutral controls add no
  adjustment steps. Every photo receives the same new adjustment, preserving
  any existing project adjustments.
- Originals remain unchanged. The UI exports JPEG copies; the adapter also
  accepts PNG. Each job reserves a fresh directory; each input has a separate
  output subdirectory, including equal filenames from different providers.
- Progress and failures are per photo. A failed input does not stop subsequent
  photos. Cancel means finish the current photo and stop before the next.
  Releasing a terminal snapshot never removes output files.
- No new C ABI symbols or desktop changes. Additive JSON commands retain ABI 2
  according to the versioning rule in `contract.md`.

## Verification

- Rust mobile FFI: **32/32 passed**, including four new batch tests. Real PNG
  inputs are processed with +1 EV and 50% resize; assertions check brighter
  pixels, reduced dimensions, unchanged source bytes, separate outputs for equal
  filenames, continuation after a missing input and an unchanged editor session.
  Other cases cover rejected file-writing/action steps, output errors,
  pre-cancellation and terminal snapshot release.
- Standalone Swift model checks passed: ordered selection/exclusion, neutral
  export, adjustment command plan, invalid values and partial-failure decoding.
- iOS simulator app build passed. iPad native flow passed: two real PNG fixtures,
  deselect one, apply exposure and resize, create exactly one copy, open it.
- Android arm64 debug APK build passed after matching all Swift declarations of
  `pc_engine_execute` (P-128).
- Small-screen iPhone SE native batch flow passed with the same selection,
  processing and reopening assertions. Both simulator outputs were inspected:
  the selected 32×24 PNG became a 16×12 JPEG; the deselected file had no output.
  Final iPad regression run passed **3/3**
  (batch, editor chrome/layers, existing Photos picker). Both host builds passed.

The native flow supplies deterministic PNG inputs through a debug launch action;
it does not automate the new system multi-file picker. No Android device batch
run, large-camera-photo memory measurement or rotation/pinch benchmark is claimed.
Existing unused/dead-code and toolchain warnings remain in build output.

The v3 HTML was served over local HTTP and checked in the browser. Its batch
action is an entry/toast demonstration, not a complete parameter-dialog flow.
The selected-count/file-size mismatch was corrected, and select-all plus disabled
actions for an empty selection were wired up.

## Remaining work and acceptance

1. Accurate white balance (temperature/tint), with a defined engine operation;
   the current single-photo temperature approximation is not accurate WB.
2. Before-apply image preview, thumbnails and validation with real camera files.
3. Gallery/capture-list multi-selection as the product entry, reusable presets,
   optional per-photo local operations and selective retry.
4. Explicit choice between export copies and editing multiple projects; the
   latter needs per-project history/undo and save semantics. This initial slice
   exports copies and does not claim project batch undo.
5. App background/lifecycle behavior, import cache retention and output
   sharing/publication. The worker is in-process, not an OS background service;
   jobs are not persisted across process termination. Outputs are app-owned
   and can be opened in the editor; batch does not publish directly to Photos.
6. Real iOS/Android large-file memory and interaction performance acceptance.

Pitfalls updated: P-128. Contract and plan updated alongside implementation.

## Small-screen panel

![Shared batch panel on iPhone SE, using synthetic test inputs](assets/S36-batch-phone.png)
