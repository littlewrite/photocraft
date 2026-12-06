# IME probe

A deterministic `InputMethodService` for the mobile spike. Four buttons drive
the InputConnection paths a Chinese IME uses — `setComposingText("nihao")`,
`commitText("你好")`, clear the composing region, and `commitText("😀")` — so a
text field can be checked without a language pack.

Build with the SDK build tools only (no Gradle):

```bash
./build.sh
adb install -r build/ime-probe.apk
adb shell ime enable dev.photocraft.ime/.ProbeIme
adb shell ime set dev.photocraft.ime/.ProbeIme
```

On the API 37 emulator image the service is selected but never shown
(`ImeTracker ... onCancelled at PHASE_CLIENT_REPORT_REQUESTED_VISIBLE_TYPES`,
P-064). It is kept for a retry on another image; Gboard English is the current
control for the composing/commit path.
