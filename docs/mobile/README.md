# PhotoCraft Mobile — cross-platform program

**Status:** Draft, active
**Last updated:** 2026-12-06
**Current gate:** G7 — mobile product shell, with the [v4.1 product prototype](prototypes/product/README.md) now awaiting review (2026-12-07; implementation acceptance remains separate). iOS and Android share the Rust engine and Swift editor panels. General batch processing has an initial export-copy implementation ([S36](spikes/S36-general-batch.md)); the adaptive editor workspace uses current window bounds with an initial Android hinge-safe region ([S37](spikes/S37-adaptive-workspace.md)). Gallery, capture-results navigation, history/compare and complete batch workflows remain open. Earlier vertical slices and hardware evidence are retained in the spike records; current rotation/pinch performance and real foldable behavior still need hardware acceptance.
**Owner:** TBD

> 中文摘要：三端共用同一份 SwiftUI 源码（mobile/Sources/PhotoCraftMobile）；iOS 用 Apple 原生 SwiftUI 编译，Android/Harmony 用 CrossSwift 编译；Rust engine 通过 C ABI 暴露命令、事件、job 和渲染；画布走原生 surface，经 nativeSurface 语义节点挂到 SwiftUI 树，CrossSwift 不在逐帧渲染路径；平台服务和 AI 仍然是每 OS 的薄插件；桌面 egui/craft 不动。Harmony 产品 UI 正在从手写 ArkUI 迁到这条共享路径（ADR-013，P-004 已关闭）；probe/spike 只作验证，不进产品。

This directory is the source of truth for the mobile program. If a task, rule,
measurement or pitfall disagrees with an older chat or design note, the files
here win.

## Goal

Ship a credible PhotoCraft mobile app on iPad, iPhone, Android tablets/phones and
HarmonyOS tablets/phones without forking the document engine or the core editing
rules.

The intended architecture is:

```text
iOS        SwiftUI (Apple SDK) ─┐
Android    SwiftUI (CrossSwift) ─┼─ C ABI ─→ Rust engine
HarmonyOS  SwiftUI (CrossSwift) ─┘            ├─ Session / commands / events / jobs
                                               ├─ wgpu → CAMetalLayer / ANativeWindow / OH_NativeWindow
                                               └─ CPU compositor fallback

Platform services: thin C ABI → ObjC / Kotlin / ArkTS adapters
AI:                 engine jobs → shared ORT models + optional platform backends
Desktop:            photocraft egui/craft, unchanged
```

The shared unit is the SwiftUI source, not a CrossSwift runtime on iOS. Apple
targets compile against Apple's SDK; CrossSwift is used only where Apple's SDK is
absent.

## Non-goals

- Do not migrate the desktop app from egui/craft to CrossSwift or SwiftUI.
- Do not aim for full Photoshop parity on mobile in the first milestone.
- Do not run the three mobile platforms in parallel before the decision gates.
- Do not run CrossSwift's compatibility runtime on iOS.
- Do not put SwiftUI, Compose or ArkUI types into the Rust engine.
- Do not make an LLM a dependency for pixel editing, masks or geometry.
- Do not promise HarmonyOS support before the G3 canvas spike passes.

## Boundaries

| Layer | Owns | Must not |
|---|---|---|
| Rust engine | Document state, commands, jobs, undo/redo, rendering, AI job execution | Know about SwiftUI, Compose, ArkUI or platform UI types |
| SwiftUI shell | Layout, navigation, controls, panels, text input presentation | Mutate document state directly |
| Canvas | Native surface handed to the engine | Copy a full frame into a SwiftUI `Image` every refresh |
| Platform services | File/photo pickers, camera, USB transport, share, lifecycle | Contain PTP/CCAPI protocol logic |
| AI | Model execution, result normalization, progress/cancel | Run on the UI thread or own document state |
| Desktop | egui/craft product surface | Change because of mobile work |

## Baseline

Measured or checked on 2026-12-04:

- Xcode 16.4 (16F6), Swift 6.1.2 on macOS.
- Android SDK is installed; NDK 27.3.13750724 and 23.1.7779620 are present;
  platforms 33–36.1 and build-tools 36–37 are present.
- `cargo`/`rustc` were not on `PATH` in the shell used for this review. Activate
  the pinned Rust 1.100.0 toolchain before G1.
- `../nativeapi` is not present next to `crossswift`. Android may not need it;
  desktop/Harmony builds do. This is part of M0-02.
- CrossSwift is MIT-licensed and partially compatible; pin a commit and keep a
  fork path.
- CrossSwift Android exposes `AndroidNativeSurface` with raw window, resize,
  destroy and vsync callbacks (`Sources/SwiftUIAndroid/AndroidHost.swift`).
- CrossSwift Harmony hosts an ArkUI tree. The XComponent / `OH_NativeWindow`
  surface bridge is now proven in `crossswift/Examples/HarmonyRuntimeProbe`
  (`canvas_slice.cpp`): a SwiftUI `nativeSurface` node owns an XComponent and the
  real engine presents into it. The product Harmony UI is migrating onto this
  shared SwiftUI path; the legacy hand-written ArkUI in `mobile/harmony` is the
  implementation being replaced, not a constraint on CrossSwift.
- wgpu 30's GLES backend has an `Rwh::OhosNdk` path; Vulkan on OHOS still needs
  device verification.
- PhotoCraft's engine already has a command seam:
  `Session::execute(id, params)` in `crates/engine-core/src/session/execute.rs`.
- PhotoCraft's GPU compositor can hand finished chunks to a caller sink
  (`crates/gpu/src/lib.rs`), which is suitable for direct surface presentation.
- `engine-core` pulls `photocraft-ipp` on non-wasm/non-Windows targets, including
  iOS and Android. A `mobile` feature gate is required.
- The workspace forbids `unsafe`; the FFI crate needs a scoped exception.

## Decisions

The [Android interactive performance baseline](spikes/android-interactive-performance.md)
records large-photo preview timings and the remaining editor stalls.

The decision log is [decisions.md](decisions.md). The short version:

1. All three platforms compile one shared SwiftUI source: iOS with Apple's
   SwiftUI, Android/Harmony with CrossSwift (ADR-013).
2. Desktop stays on egui/craft.
3. The engine contract is a narrow C ABI with commands, events and jobs.
4. The canvas is a native surface owned by the engine, not a SwiftUI image.
5. AI runs in engine jobs; platform backends are optional accelerators.
6. PTP/CCAPI/PTP-IP live in Rust; platform adapters only provide transport.
7. Android vertical slice first; iOS second; Harmony last.
8. No feature work before G1 passes.

## How to use this directory

1. Read [rules.md](rules.md) before changing code.
2. Pick a task from [plan.md](plan.md); do not invent a parallel task list.
3. Record measurements and evidence in the task row or a linked spike note.
4. When a new failure mode appears, add it to [pitfalls.md](pitfalls.md) before
   fixing it.
5. When a decision changes, update [decisions.md](decisions.md) and the summary
   above in the same change.

## Files

| File | Purpose |
|---|---|
| [plan.md](plan.md) | Gates, task board, spike acceptance criteria, task log |
| [conclusion.md](conclusion.md) | G1 feasibility verdict, answers to the architecture questions, next steps |
| [demo.md](demo.md) | Exact commands to rebuild and run the Android, iOS and HarmonyOS demos |
| [contract.md](contract.md) | The C ABI v1: versioning, ownership, threads, command and event envelopes |
| [editor-interaction.md](editor-interaction.md) | The editor interaction contract: three-layer dock, one tool at a time, fixed canvas, crop/mode rules; Phase 1 is iOS only |
| [rules.md](rules.md) | Must / must-not / should rules and review checklist |
| [pitfalls.md](pitfalls.md) | Known pitfalls, symptoms, mitigations, incident log |
| [decisions.md](decisions.md) | Architecture decision records |
| [spikes/README.md](spikes/README.md) | Spike report template and index |
| [prototypes/README.md](prototypes/README.md) | Current mobile / Pad / desktop product prototype and interaction map |
