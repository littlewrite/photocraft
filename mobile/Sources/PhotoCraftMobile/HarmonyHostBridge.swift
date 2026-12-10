// Product-side Harmony host bridge.
//
// The shared SwiftUI tree is mounted by `photocraftHarmonyCreate` in
// PhotoCraftDemo.swift. That calls `HarmonySurfaceHost.retain`, which parks the
// root view in `HarmonyHost.pendingRootView` until a mount handler is installed.
// This file installs that handler and drives the CrossSwift renderer through a
// plain C ABI, exactly the shape the Harmony XComponent/NAPI host expects.
//
// Everything here is gated on `PHOTOCRAFT_HARMONY`, which mobile/Package.swift
// defines only when `CROSS_SWIFTUI_HARMONY=1`. iOS keeps Apple SwiftUI and
// Android keeps its JNI path; neither compiles these symbols.

#if PHOTOCRAFT_HARMONY

import Foundation
import SwiftUI
import SwiftUIRuntime

@MainActor private var photoCraftRenderer: Renderer?
@MainActor private var photoCraftBackend: HarmonyBackend?
@MainActor private var photoCraftSize = Size(width: 0, height: 0)

/// Install the renderer and its JSON update channel. The Harmony native module
/// calls this once when the root component is created, passing its own context
/// and update callback. `photocraftHarmonyCreate` may run before or after this.
@MainActor
@_cdecl("photocraftHarmonyConfigure")
public func photocraftHarmonyConfigure(
    _ context: UnsafeMutableRawPointer,
    _ update: HarmonyUpdate,
    _ width: Double, _ height: Double, _ pixelsPerPoint: Double
) {
    let backend = HarmonyBackend(context: context, update: update, pixelsPerPoint: pixelsPerPoint)
    // ArkTS drives VSync (`displaySync` → event 18), so the backend must not
    // also run its own fallback animation timer.
    backend.usesExternalFrameDriver = true
    photoCraftBackend = backend
    photoCraftSize = Size(width: width, height: height)
    HarmonyHost.activeHostMountHandler = { view in
        let renderer = Renderer(
            backend: backend,
            root: view,
            size: photoCraftSize,
            layoutEngine: LayoutEngine(textMeasurer: backend.measureText)
        )
        photoCraftRenderer = renderer
        renderer.mount()
    }
    // If the Swift root was retained before the native module was ready, mount
    // it now instead of waiting for a second retain.
    if let pending = HarmonyHost.pendingRootView {
        HarmonyHost.activeHostMountHandler?(pending)
    }
}

@MainActor
@_cdecl("photocraftHarmonyResize")
public func photocraftHarmonyResize(_ width: Double, _ height: Double) {
    photoCraftSize = Size(width: width, height: height)
    photoCraftRenderer?.resize(to: photoCraftSize)
}

/// The native XComponent host needs the registry token of the one surface
/// delegate the shared tree owns (`CanvasController`). It forwards the OS
/// window to `harmonySurfaceDidCreate` instead of attaching the engine itself,
/// so SwiftUI and the engine agree on attach/resize/detach.
@MainActor
@_cdecl("photocraftHarmonySurfaceToken")
public func photocraftHarmonySurfaceToken() -> Int32 {
    Int32(sharedCanvas.token)
}

/// Forward an ArkUI gesture/text event to the matching SwiftUI semantic node.
/// Event codes match the one wire format the ArkTS host emits and
/// `HarmonyBuilder` documents; the probe stub keeps an identical copy so a gate
/// run verifies the map the app actually uses.
@MainActor
@_cdecl("photocraftHarmonyEvent")
public func photocraftHarmonyEvent(_ id: Int, _ event: Int32, _ text: UnsafePointer<CChar>?) {
    guard let renderer = photoCraftRenderer else { return }
    let node = NodeID(rawValue: id)
    let payload = text.map(String.init(cString:)) ?? ""
    switch event {
    case 1: renderer.performTap(node)
    // ArkTS sends 2 when the pointer enters and 3 when it leaves.
    case 2: renderer.interact(node, .hover(true))
    case 3: renderer.interact(node, .hover(false))
    case 4: renderer.interact(node, .pressed(true))
    case 5: renderer.interact(node, .pressed(false))
    case 7: renderer.input(id: node, event: 7, text: payload)
    case 8: renderer.interact(node, .focus(true))
    case 9: renderer.interact(node, .focus(false))
    case 10: renderer.performBoolInput(node, value: payload == "1" || payload == "true")
    case 11:
        // ArkUI sends a slider's value as a number and a tap as a JSON point
        // payload; both arrive as 11, so the payload shape decides.
        if let value = Double(payload) {
            renderer.performDoubleInput(node, value: value, ended: true)
        } else {
            renderer.performTap(node)
        }
    case 12:
        if let index = Int(payload) { renderer.performIntInput(node, value: index) }
    case 13:
        if let delta = Int(payload) { renderer.performStepInput(node, delta: delta) }
    case 14: renderer.performBackInput(node)
    case 15: renderer.dismissActivePresentation()
    case 16: _ = renderer.input(id: node, event: 6, value: 13)
    case 17:
        if let code = Int(payload) { _ = renderer.input(id: node, event: 6, value: code) }
    case 18: _ = photoCraftBackend?.tickAnimation()
    case 19:
        // Pointer stream from a drag region: "phase|x|y" in root points.
        let parts = payload.split(separator: "|")
        if parts.count == 3, let phase = Int(parts[0]),
            let x = Double(parts[1]), let y = Double(parts[2]) {
            _ = renderer.input(id: node, event: phase, point: CGPoint(x: x, y: y))
        }
    default: break
    }
}

/// The ArkTS page reports the system colour scheme; SwiftUI views read it from
/// the backend environment and repaint.
@MainActor
@_cdecl("photocraftHarmonySetColorScheme")
public func photocraftHarmonySetColorScheme(_ isDark: Int32) {
    guard let backend = photoCraftBackend else { return }
    let target: ColorScheme = isDark != 0 ? .dark : .light
    guard backend.environment.colorScheme != target else { return }
    backend.environment.colorScheme = target
    photoCraftRenderer?.setNeedsRender()
    photoCraftRenderer?.renderIfNeeded()
}

@MainActor
@_cdecl("photocraftHarmonyUnmount")
public func photocraftHarmonyUnmount() {
    photoCraftRenderer = nil
    photoCraftBackend = nil
    HarmonyHost.resetMountedRoot()
}

#endif
