import SwiftUI

/// One second-level entry of a tool group. An entry that the engine cannot do
/// yet stays visible but disabled, so the row teaches the target structure
/// without pretending the feature works.
struct EditorGroupEntry: Identifiable, Hashable {
    let title: String
    var enabled: Bool = true

    var id: String { title }
}

/// One filter preset. `lut` is the engine's built-in Color Lookup name; the
/// first preset has none and shows the untouched document.
struct FilterPreset: Identifiable {
    let title: String
    let lut: String?

    var id: String { title }
}

let pcFilterPresets: [FilterPreset] = [
    FilterPreset(title: "原图", lut: nil),
    FilterPreset(title: "暖阳", lut: "warm"),
    FilterPreset(title: "冷调", lut: "cool"),
    FilterPreset(title: "青橙", lut: "tealOrange"),
    FilterPreset(title: "漂白", lut: "bleachBypass"),
    FilterPreset(title: "褪色", lut: "fadedFilm"),
    FilterPreset(title: "夜戏", lut: "dayForNight"),
    FilterPreset(title: "黑白", lut: "monoContrast"),
    FilterPreset(title: "冲印", lut: "crossProcess"),
]

/// The editor's first level, in product order. Groups without an engine path
/// are disabled rather than hidden: the row shows where each tool will live.
enum EditorGroup: String, CaseIterable, Identifiable {
    case filter
    case edit
    case selection
    case color
    case remove
    case text
    case sticker
    case frame
    case doodle
    case mosaic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .filter: return "滤镜"
        case .edit: return "编辑"
        case .selection: return "选区"
        case .color: return "调色"
        case .remove: return "消除"
        case .text: return "文字"
        case .sticker: return "贴纸"
        case .frame: return "边框"
        case .doodle: return "涂鸦"
        case .mosaic: return "马赛克"
        }
    }

    var symbol: String {
        switch self {
        case .filter: return "camera.filters"
        case .edit: return "crop.rotate"
        case .selection: return "rectangle.dashed"
        case .color: return "paintpalette"
        case .remove: return "eraser"
        case .text: return "textformat"
        case .sticker: return "face.smiling"
        case .frame: return "rectangle.on.rectangle"
        case .doodle: return "scribble"
        case .mosaic: return "square.grid.3x3.fill"
        }
    }

    /// Groups whose entries lead to an engine-backed path today.
    var isAvailable: Bool {
        switch self {
        case .edit, .selection, .color, .text, .remove, .mosaic: return true
        default: return false
        }
    }

    /// The row the edit head shows for this group, when it has one.
    var entries: [EditorGroupEntry] {
        switch self {
        case .filter:
            return pcFilterPresets.map { EditorGroupEntry(title: $0.title) }
        case .edit:
            return [
                EditorGroupEntry(title: "裁剪"),
                EditorGroupEntry(title: "旋转"),
                EditorGroupEntry(title: "矫正", enabled: false),
                EditorGroupEntry(title: "透视", enabled: false),
            ]
        case .selection:
            return [
                EditorGroupEntry(title: "智能"),
                EditorGroupEntry(title: "矩形"),
                EditorGroupEntry(title: "套索"),
            ]
        case .color:
            return [
                EditorGroupEntry(title: "光效"),
                EditorGroupEntry(title: "色彩"),
                EditorGroupEntry(title: "细节"),
                EditorGroupEntry(title: "光线矫正"),
            ]
        default:
            return []
        }
    }
}

/// Primary tool rail: one horizontally scrolling row of 44 pt targets. The
/// active group alone carries the accent so the canvas keeps the attention.
struct EditorDock: View {
    var active: EditorGroup?
    var select: (EditorGroup) -> Void
    /// Groups this host can run even though the shared table still lists them
    /// as unbuilt. Android and Harmony keep them disabled until their host
    /// side exists.
    var extraAvailable: Set<EditorGroup> = []

    var body: some View {
        EditorBar {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(EditorGroup.allCases) { group in
                        PanelTile(
                            title: group.title,
                            symbol: group.symbol,
                            isSelected: group == active,
                            isEnabled: group.isAvailable || extraAvailable.contains(group),
                            minWidth: 46
                        ) {
                            select(group)
                        }
                        .accessibilityIdentifier("editor.tool.\(group.rawValue)")
                    }
                }
                .padding(.horizontal, 6)
            }
        }
        .overlay(
            Rectangle().fill(MobileStyle.hairlineDark).frame(height: 1),
            alignment: .top
        )
    }

    /// The rail and the edit head share one height, so opening a tool never
    /// resizes the canvas below it.
    static let height: CGFloat = 56
}

/// The group's second level as a plain row. Hosts without an edit head show it
/// above the panel; the edit head carries the same entries between ✕ and ✓.
struct EditorEntriesRow: View {
    var entries: [EditorGroupEntry]
    var selected: Int?
    var select: (Int) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(entries.indices, id: \.self) { index in
                    let entry = entries[index]
                    PanelTab(
                        title: entry.title,
                        isSelected: index == selected,
                        isEnabled: entry.enabled
                    ) {
                        select(index)
                    }
                    .accessibilityIdentifier("editor.head.entry.\(index)")
                }
            }
            .padding(.horizontal, 2)
        }
    }
}

/// The foot of an open edit: ✕ at the leading end puts the edit down, ✓ at the
/// trailing end keeps it, and the group's entries sit between them. The row
/// replaces the tool rail while the edit is open, so one tap leaves.
struct EditorEditHead: View {
    var closeLabel: String
    var close: () -> Void
    var doneLabel: String?
    var done: (() -> Void)?
    var doneEnabled: Bool = true
    /// A short readout between the ends when there are no entries.
    var caption: String?
    /// Second-level entries shown between ✕ and ✓, as in the reference row.
    var entries: [EditorGroupEntry] = []
    var selectedEntry: Int?
    var onSelectEntry: ((Int) -> Void)?

    var body: some View {
        EditorBar {
            HStack(spacing: 4) {
                EditorBarIcon(symbol: "xmark", label: closeLabel,
                              identifier: "editor.panel.close", action: close)
                if entries.isEmpty {
                    Spacer(minLength: 8)
                    if let caption, !caption.isEmpty {
                        Text(caption)
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundColor(MobileStyle.chromeSecondary)
                            .lineLimit(1)
                            .accessibilityIdentifier("editor.panel.caption")
                    }
                    Spacer(minLength: 8)
                } else {
                    EditorEntriesRow(entries: entries, selected: selectedEntry,
                                     select: { onSelectEntry?($0) })
                }
                if let done, let doneLabel {
                    EditorBarIcon(symbol: "checkmark", label: doneLabel,
                                  identifier: "editor.panel.done",
                                  tint: MobileStyle.accent, isEnabled: doneEnabled,
                                  action: done)
                } else {
                    Color.clear.frame(width: MobileStyle.touchTarget, height: MobileStyle.touchTarget)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 8)
        }
    }
}
