# S15 — Open any supported file from the phone picker

Status: DONE (iOS and Android simulators).

## Question

The product Open button only accepted `.pcraft`. A phone user with a PSD from a
desktop (or a photo from Files) had no way in, and a PSD whose pixel estimate
is above the 2 GB soft limit failed with a log line and no explanation.

## Shape

One rule on both hosts: the picker accepts the native bundle and the formats
the importer understands; `.pcraft` opens in place, everything else imports.

- iOS `fileImporter` types: `pcraft`, `psd`, `psb`, `tif`, `tiff`, `png`,
  `jpg`, `jpeg`, `heic` (`UTType(filenameExtension:)` resolves all of them,
  including `ai.storyteller.photocraft.document` for the bundle).
- Android `OpenDocument` stays `*/*` (MIME filtering is inconsistent across
  providers) and routes on the display name's extension.
- Both pass the provider's descriptor to Rust; no cache copy.
- Everything that is not `.pcraft` goes through `pc_engine_import_fd`.

## High-memory approval

`pc_engine_import_approval()` returns the estimate behind the last refused
import (`{"pending":true,"required":2877078304,…}`), and
`pc_engine_import_fd_approved(fd)` retries with
`ImportOptions.psd_high_memory_approved`.

The hosts show a dialog instead of a silent failure:

- iPad OCR: `需要更多内存 / 这个文件预计需要约 2.9 GB 像素内存。 / 继续可能让系统因内存不足结束应用。 / 取消 / 仍然打开`.
- Android uses the same copy in an `AlertDialog`, then reopens the descriptor
  and retries.

## Evidence

- iPad, `IMG_0827.psd` (705 MB) through the product entry point without
  approval: the dialog above appears, log `approval required for 2877078304 bytes`.
- Same file with the approval path: `import ok 4667x10000 15 top-level layers
  in 1621 ms`, top bar `4667×10000`, poster renders. This is the function the
  dialog's 仍然打开 button calls.
- Android emulator, `IMG_7738.psd` picked in the system Downloads UI:
  `import ok 1200x1800 6 top-level layers in 135 ms`, poster renders.
- Android emulator, `portrait.pcraft` picked the same way:
  `open pcraft ok 825x1100 … in 28 ms`.
- The 2 GB Android emulator is not a valid host for the 705 MB approval path;
  the dialog is exercised on the iPad and by the same Kotlin code on a device
  with enough RAM.

## Not done

- The Open dialog does not show recent documents yet.
- Saving after importing a PSD writes `.pcraft` (Save As has no format choice).
