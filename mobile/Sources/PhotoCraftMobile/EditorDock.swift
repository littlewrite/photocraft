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
        case .filter, .edit, .selection, .color, .text, .remove, .mosaic: return true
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

/// One entry of the editor's tool rail. Tool groups start an edit; 图层 and
/// 历史 open the same slot but list or replay state instead of holding an
/// edit, which is why they are not `EditorGroup`s and carry no entries.
///
/// Having them in this list is what keeps a host from growing a second rail:
/// one list, one selection contract, one set of identifiers, whichever axis
/// the window happens to use.
enum EditorRailItem: Hashable, Identifiable {
    case group(EditorGroup)
    case layers
    case history

    var id: String {
        switch self {
        case .group(let group): return group.rawValue
        case .layers: return "layers"
        case .history: return "history"
        }
    }

    var title: String {
        switch self {
        case .group(let group): return group.title
        case .layers: return "图层"
        case .history: return "历史"
        }
    }

    var symbol: String {
        switch self {
        case .group(let group): return group.symbol
        case .layers: return "square.3.layers.3d"
        case .history: return "clock.arrow.circlepath"
        }
    }

    var isEnabled: Bool {
        switch self {
        case .group(let group): return group.isAvailable
        case .layers, .history: return true
        }
    }

    /// One identifier for both axes, so a UI test or a host never has to know
    /// whether the rail is stacked sideways or stood on end.
    var accessibilityID: String { "editor.tool.\(id)" }

    /// The tool groups, in product order. 图层 / 历史 are not here: they list
    /// or replay state instead of starting an edit, they keep their own place
    /// in the top bar, and mixing them into this row only ever produced a
    /// divider or a pinned segment nobody asked for.
    static let tools: [EditorRailItem] = EditorGroup.allCases.map(EditorRailItem.group)
}

/// The editor's one tool rail: the same items on either axis, horizontal at
/// the foot or vertical on the trailing edge. Only the axis changes with the
/// window — the host keeps no second rail that could disagree about what is
/// open. 图层 / 历史 are not rail items; they keep their top-bar buttons.
struct EditorToolRail: View {
    var items: [EditorRailItem] = EditorRailItem.tools
    var active: EditorRailItem?
    var axis: Axis = .horizontal
    var select: (EditorRailItem) -> Void

    var body: some View {
        switch axis {
        case .horizontal:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) { tiles(items) }
                    .padding(.horizontal, 6)
            }
            .frame(height: EditorDock.height)
            .background(MobileStyle.chrome)
            .overlay(
                Rectangle().fill(MobileStyle.hairlineDark).frame(height: 1),
                alignment: .top
            )
        case .vertical:
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 2) { tiles(items) }
                    .padding(.vertical, 6)
            }
            .background(MobileStyle.chrome)
            .overlay(
                Rectangle().fill(MobileStyle.hairlineDark).frame(width: 1),
                alignment: .leading
            )
        }
    }

    private func tiles(_ list: [EditorRailItem]) -> some View {
        ForEach(list) { item in
            PanelTile(title: item.title,
                      symbol: item.symbol,
                      isSelected: item == active,
                      isEnabled: item.isEnabled,
                      minWidth: axis == .horizontal ? 46 : 54) { select(item) }
                .accessibilityIdentifier(item.accessibilityID)
        }
    }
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
