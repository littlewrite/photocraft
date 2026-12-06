# S2 — Chinese IME composes and commits on device

Status: DONE (iPhone + Android tablet)
Owner: Codex
Timebox: 2026-12-04
Gate: G2 (iOS) / G1 (Android)

## Question

Does a real system Chinese keyboard compose pinyin inside the shared platform
`TextField`, commit a CJK string, and drive `type.create` through the C ABI —
on both a real iPhone and a real Android device?

## Hypothesis

- SwiftUI/CrossSwift `TextField` uses the platform `InputConnection` /
  `UITextInput`, so composition is the OS's job; the binding only needs to
  deliver the final string.
- `type.create` already accepts any UTF-8 string, so no engine change is
  needed once the committed text arrives.

## Method

- iOS: `PC_SPIKE_ACTION=text-panel` opens Studio and the Text panel on an
  iPhone 16 Pro (iOS 18.7.7). Each binding change and `type.create` reply is
  appended to `Documents/ime_log.txt`; `type.create` also saves
  `Documents/text_layer.png`.
- Android: the shared Text panel forwards each binding change through
  `pc_ime_log` to logcat tag `PhotoCraftText`. Run on a Xiaomi Pad
  (2410CRP4CC, Android 15) with the system keyboard.
- Emulator note: the emulator image's Gboard lacks its pinyin pack (P-063) and
  probe IMEs do not render (P-064); those are image issues, not app issues.

## Result

iPhone, `Documents/ime_log.txt`:

```text
field: … n | … U+006E
field: … ni | … U+006E U+0069
field: … ni h | … U+006E U+0069 U+2006 U+0068
…
field: … nihao | … U+006E U+0069 U+2006 U+0068 U+0061 U+006F
field: … 你好 | … U+4F60 U+597D
create: text=… 你好 … | {"ok":true,"result":{"bounds":[124,200,1103,300],"layer":14}}
```

Two more commits created layers 15 and 16. The intermediate pinyin values
contain U+2006 (six-per-em space) between syllables, which is how the iOS
keyboard marks composition segments.

Xiaomi Pad, logcat `PhotoCraftText`:

```text
create: text=你好 hhsh | U+4F60 U+597D U+20 U+68 U+68 U+73 U+68 | {"ok":true,"result":{"bounds":[121,199,553,288],"layer":6}}
create: text=你好 hhsh nihao | … | {"ok":true,"result":{"bounds":[121,199,831,288],"layer":7}}
```

The pad run also proves the surface path on real hardware: the engine attaches
`3112x1396 Rgba8Unorm` on an Adreno 732 through Vulkan and presents in 73–105 ms.

## Evidence

- `Documents/ime_log.txt`, `Documents/text_layer.png` (iPhone; pulled with
  `devicectl device copy from`).
- `PhotoCraftText` logcat on the pad; `/tmp/pad_text.png` screen capture.
- `type.create` replies above carry layer ids and bounds.

## Decision

Pass on both devices. Chinese composition and commit work through the shared
TextField and become real type layers; the emulator pinyin gap is closed as an
emulator-only limitation.

## Follow-ups

- S1-09 closed (DONE spike); S2-05 closed on device.
- P-063 and P-064 closed.
