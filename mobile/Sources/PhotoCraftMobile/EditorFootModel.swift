import SwiftUI

/// The edit-session foot is a small state machine: what ✕ cancels, what ✓
/// commits, and what the middle row means. It deliberately covers only panels
/// that *change the document*. 图层 and 历史 are navigation -- they list or
/// replay state instead of holding a pending edit -- so they keep their own
/// titles, heights and close behaviour and stay outside this model. Forcing
/// them into one "panel" abstraction has already cost us a header row and a
/// mismatched close label once; do not repeat it.
enum EditorFootMode {
    case selection(scopeActive: Bool)
    case move
    case crop
    case adjust
    case layers
    case filter
    case text
    case desktopTool
    case transform

    /// One priority order for the foot. The host keeps its own actions; this
    /// only decides which edit owns the bar when flags overlap.
    static func resolve(showAI: Bool, scopeActive: Bool,
                        moveMode: Bool, cropMode: Bool,
                        showAdjust: Bool, showLayers: Bool,
                        filterMode: Bool, showText: Bool,
                        showDesktopTool: Bool, showTransform: Bool) -> EditorFootMode? {
        if showAI { return .selection(scopeActive: scopeActive) }
        if moveMode { return .move }
        if cropMode { return .crop }
        if showAdjust { return .adjust }
        if showLayers { return .layers }
        if filterMode { return .filter }
        if showText { return .text }
        if showDesktopTool { return .desktopTool }
        if showTransform { return .transform }
        return nil
    }
}

/// Everything `EditorEditHead` needs to draw one foot, resolved from one mode
/// instead of nine independent `if showX` chains. Actions stay with the host;
/// only the *semantics* -- labels, middle content, enablement -- are shared.
struct EditorFootModel {
    var mode: EditorFootMode
    var close: () -> Void
    var done: (() -> Void)?
    var doneEnabled: Bool = true
    var caption: String?
    var entries: [EditorGroupEntry] = []
    var selectedEntry: Int?
    var onSelectEntry: ((Int) -> Void)?

    var closeLabel: String {
        switch mode {
        case .selection(let scopeActive): return scopeActive ? "清除选区" : "关闭选区"
        case .move: return "退出移动"
        case .crop: return "取消"
        case .adjust: return "收起"
        case .layers: return "关闭图层"
        case .filter: return "取消滤镜"
        case .text: return "关闭文字"
        case .desktopTool: return "关闭"
        case .transform: return "取消变换"
        }
    }

    var doneLabel: String? {
        switch mode {
        case .selection: return "保留选区"
        case .crop: return "应用裁切"
        case .adjust: return "完成调整"
        case .transform: return "应用变换"
        case .filter: return "应用滤镜"
        case .text: return "添加文字"
        case .move, .layers, .desktopTool: return nil
        }
    }
}

extension EditorEditHead {
    init(model: EditorFootModel) {
        self.init(closeLabel: model.closeLabel,
                  close: model.close,
                  doneLabel: model.doneLabel,
                  done: model.done,
                  doneEnabled: model.doneEnabled,
                  caption: model.caption,
                  entries: model.entries,
                  selectedEntry: model.selectedEntry,
                  onSelectEntry: model.onSelectEntry)
    }
}
