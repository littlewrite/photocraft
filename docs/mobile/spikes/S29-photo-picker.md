# S29 — Import from the system photo picker

Status: DONE (iOS simulators + Android emulator).

## Question

The Open dialog could import a photo from Files, but a phone user starts in
the Photos app. Can the editor accept a photo from the system picker without
asking for full photo-library read access, and still reach the same importer?

## Shape

- iOS uses SwiftUI `photosPicker(isPresented:selection:matching: .images)`.
  The picker runs out of process, so no `NSPhotoLibraryUsageDescription` is
  needed and the app never enumerates the library.
- `PhotosPickerItem.loadTransferable(type: Data.self)` yields bytes, not a
  URL. The bytes are written to an app-owned temporary file named with the
  item's preferred extension and then go through `pc_engine_import_fd`, the
  same path as Files and the camera capture.
- The product row gains `相册`; iOS status reports
  `从相册载入 N KB · imported picked-….jpeg` on success.
- Android 13+ uses the out-of-process `PickVisualMedia` system picker and
  older releases use `GetContent("image/*")`. The returned content URI goes
  through `openFileDescriptor` and the same `pc_engine_import_fd`; the app
  requests no library-wide storage or media permission.

## Evidence

- iPad Pro 13-inch: `从相册载入 54 KB · imported picked-1796432318114.jpeg`
  (the 1600×1200 studio export previously added to the simulator library).
- iPhone SE: same flow, `picked-1796432331523.jpeg`, 6.8 s.
- `testPhotoLibraryPickerImports` is flow 24 in the headless suite. It selects
  `app.images["PXGGridLayout-Info"]`; a `collectionViews.cells` query hits the
  iPad picker's sidebar instead of the photo grid.
- Android emulator (API 37): tapping `相册` opened
  `com.google.android.photopicker`. Selecting one image and tapping Done
  returned `content://media/picker/0/.../media/191 (191.jpg)`; logcat then
  recorded `import ok 1024x768 1 top-level layers in 27 ms` and
  `present full 996x1453 doc 1024x768 in 36 ms`.

## Not done

- Very large assets are read into one `Data` on iOS; a file-backed copy would
  bound memory for 45 MP+ originals.
