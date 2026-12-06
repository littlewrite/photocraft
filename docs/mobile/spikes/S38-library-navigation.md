# S38 — Library, projects and editor navigation

Date: 2026-12-06
Status: IMPLEMENTED — initial product flow; full v3 visual and feature acceptance open.

## Behavior

The normal iOS and Android launch opens the app-owned Library. Library, Camera
and Projects are the three primary entries. Imported photos have bounded,
orientation-correct thumbnails; the library records copied source paths and
saved projects in `library.json`, and filters files that no longer exist.
System picker access ends after the copy. Originals are not modified.

Library selection feeds the existing general batch processor. Empty selection
cannot run; completion produces independent image copies that can be opened in
the editor. A new batch selection clears the preceding job's results. Batch
processing is not an AI-only workflow.

Returning to the library keeps the current editing session. Resume reattaches
the native rendering surface and preserves the document. Every entry that
replaces that document uses one typed request and a discard confirmation:
photo tiles, new projects, project/file opening and processed copies. Cancel
keeps the existing session. Save records an app-owned `.pcraft` in Projects;
importing a different document clears the preceding save target.

The editor has one top bar and one tool row. Camera belongs in primary
navigation, selection belongs among editing tools, and file/save/export/view
commands live under the top bar's file action. The canvas remains mounted
while this action surface is open.

## Verification

Before the subsequent visual-shell pass:

- iOS simulator application, Android arm64 debug APK and UI-test runner build.
- Fixed iPhone SE: **6/6** final native UI flows passed, covering library
  selection, real batch output, return/resume, replacement cancellation,
  save/project entry, persistence, camera navigation, editor controls, system
  Photos import and rotation.
- Fixed iPad: **5/5** final native UI flows passed, covering the same library,
  batch, editor and system Photos paths. An earlier **11/11** iPad regression
  also covered adaptive layout, transform drafts, crop, save/export and
  lifecycle behavior.
- Android emulator manually exercised library selection, real batch output,
  open copy, save and return/resume. This is emulator evidence, not physical
  tablet or foldable acceptance. Final platform checks are recorded with the
  visual-shell pass where applicable.

Generated solid-color images are the automated library fixtures. Prototype
sample photos are used only in simulator private data for human review, not
added to the application bundle.

## Limits and next work

The library is an app-owned import list, not a browser of the entire system
photo library. Projects still use filenames rather than cover/size/layer-count
metadata. Camera capture-results/session integration, history list/jump,
press-to-compare, batch preview, accurate batch white balance and per-photo
local operations remain open. Current implementation is a functional baseline;
passing flow tests does not establish v3 visual fidelity.

Android pinch support and rotation/continuous-zoom profiling remain open.
Surface lifecycle fixes are correctness changes, not measured performance wins.
Activity/process recreation restoration and physical foldable verification
remain separate acceptance work.
