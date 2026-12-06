# S27 — Export the document to Photos

Status: DONE (iOS simulators + Android emulator).

## Question

The editor could open a project, import a PSD/photo, adjust it and save the
project, but a phone user had no way to get the finished pixels out. Was the
existing full-document readback fast and correct enough to write a JPEG and
add it to Photos?

## Shape

- `AIModel.captureImage()` already composites the active document to RGBA8 at
  document size with `pc_ai_snapshot_size` + `pc_ai_snapshot`; export reuses
  that CGImage instead of adding a second readback path.
- The engine session is thread-local, so the snapshot must run on the main
  actor. One runloop hop lets `导出中…` paint first; encoding and the Photos
  write then complete asynchronously.
- The JPEG is written to `Documents/Exports/export-<epoch-ms>.jpg` as a
  durable copy and then added with `PHPhotoLibrary` +
  `PHAssetChangeRequest.creationRequestForAsset`.
- The button only reports `已导出到相册 · 已渲染 W×H · N KB` after Photos
  reports success; a refusal names the error and the local file.
- `NSPhotoLibraryAddUsageDescription` is in the Info.plist and the hand-made
  app links `Photos.framework` through `build.sh`.
- Android uses one C ABI round trip: `pc_engine_export_jpeg(path)` composites
  and encodes with `craft-image-codecs` at quality 92, then
  `pc_android_publish_image(path)` calls the activity's `publishImage` through
  JNI. API 29+ inserts a pending MediaStore row under
  `Pictures/PhotoCraft`; older releases use `MediaStore.Images.Media.insertImage`.

## Evidence

- iPad Pro 13-inch, studio fixture (1600×1200): tap 导出 →
  `已导出到相册 · 已渲染 1600×1200 · 59 KB` in 4.2 s.
  `Documents/Exports/export-1796429897999.jpg` is 1600×1200; the simulator
  Photos library gained `DCIM/100APPLE/IMG_0009.JPG` (55 KB, 1600×1200).
- iPhone SE: same status, test passed in 4.3 s.
- Large path: the 20 MP photo (`test-face.jpg`, raw 6000×3376, EXIF-rotated
  to a 3376×6000 document) exports in ~1.8 s as a 5,029 KB JPEG; the
  simulator library gained `IMG_0012.JPG` at 3376×6000. Readback + `UIImage`
  + JPEG encoding fit in one pass on the iPad simulator.
- `testExportWritesJPEGToPhotos` and `testExportLargePhoto` are flows 20–21
  in the headless suite.
- Android emulator: the new-document fixture exports as
  `已导出到相册 · 12 KB` and MediaStore publishes
  `content://media/external/images/media/191`; the file is
  `/sdcard/Pictures/PhotoCraft/export-…jpg`, 1024×768 JPEG, 12,918 bytes.
  `studio.pcraft` exports as `54 KB`, 1600×1200, 55,311 bytes.
- FFI test `export_jpeg_writes_a_decodable_image` opens the written file,
  checks the JPEG SOI and decodes it back to 64×48; FFI suite 28/28.

## Not done

- Android export uses the legacy insert below API 29; that branch is compiled
  but not run (the emulator is API 36).
- Large documents render at full size in one allocation (81 MB RGBA for
  20 MP, 100 MB for 24 MP, 180 MB for 45 MP). Streaming/tiled export and an
  explicit size/quality choice are follow-ups; the 20 MP run passes, but a
  45 MP export should be measured before claiming it.
- Photos permission is pre-granted on the fixed simulators with
  `xcrun simctl privacy <udid> grant photos-add dev.photocraft.iosspike`.
