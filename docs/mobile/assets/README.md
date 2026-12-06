# Mobile app icon

Original geometric artwork authored for PhotoCraft on 2026-12-06. No third-party
art, fonts, photographs or generated image assets are used.

The mark combines a person silhouette, a portrait phone and a camera lens.
The lens is the camera symbol; a separate camera body would crowd the mark.
Colors: navy `#162536`, off-white `#F4F8FA`, mint `#53D6C4`.

- `photocraft-mobile-icon.svg`: editable 1024-unit master with rounded background.
- `photocraft-mobile-icon-foreground.svg`: transparent foreground master.
- `photocraft-mobile-icon-1024.png`: rounded preview / legacy launcher source.
- `photocraft-mobile-icon-preview.png`: 256×256 review preview.
- iOS: `mobile/spike/ios/Resources/Assets.xcassets/AppIcon.appiconset/`.
  The installed 1024×1024 icon has an opaque square background; iOS applies its mask.
- Android: `mobile/spike/android/app/src/main/res/`.
  Adaptive launcher uses `drawable-nodpi/ic_launcher_foreground.png` over the
  navy color in `values/ic_launcher.xml`; legacy launcher PNGs cover mdpi
  through xxxhdpi.

Rasterization uses ImageMagick. Render the foreground SVG at 432×432 for the
Android adaptive asset. Render the rounded master at 1024×1024 for previews,
and at 48/72/96/144/192 pixels for Android legacy launchers. For iOS, remove
only the background rectangle's `rx` before rasterizing the SVG at 1024×1024
with the opaque navy background. Do not flatten the rounded preview onto a
white background or introduce transparent corners into the iOS asset.
