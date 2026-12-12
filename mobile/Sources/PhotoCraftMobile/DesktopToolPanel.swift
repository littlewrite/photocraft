import SwiftUI

/// One desktop-backed tool surfaced in the shared editor. Each kind runs real
/// engine commands through the host's `run` closure (see editor-interaction.md
/// 4.3). The panel is data-driven so adding another one-shot filter or
/// correction is a table entry, not a new view.
enum DesktopTool: String, CaseIterable, Identifiable {
    case smartFilter
    case correction
    case contentAware
    case perspective

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smartFilter: return "智能滤镜"
        case .correction: return "一次性校正"
        case .contentAware: return "消除·自动"
        case .perspective: return "透视"
        }
    }

    /// The foot's second-level tab label.
    var shortTitle: String {
        switch self {
        case .smartFilter: return "滤镜库"
        case .correction: return "校正"
        case .contentAware: return "自动"
        case .perspective: return "透视"
        }
    }
}

/// One parameter of a smart filter, with its input shape.
enum SmartFilterParamKind {
    case slider(range: ClosedRange<Double>, step: Double, initial: Double, decimals: Int)
    /// Engine enum/string value, e.g. `mode: "normal|horizontalOnly|verticalOnly"`.
    case options([String], initial: Int)
    case toggle(initial: Bool)
}

/// One parameter of a smart filter: an engine key plus its input shape.
struct SmartFilterParam: Identifiable {
    let key: String
    let title: String
    let kind: SmartFilterParamKind

    var id: String { key }

    /// The JSON literal this parameter sends, from a stored value.
    func json(_ value: ParamValue) -> String {
        switch (kind, value) {
        case (.slider(_, _, _, let decimals), .number(let n)):
            return decimals == 0 ? "\(Int(n.rounded()))" : "\(n)"
        case (.options(let opts, _), .option(let i)):
            return "\"\(opts[min(i, opts.count - 1)])\""
        case (.toggle, .bool(let b)):
            return b ? "true" : "false"
        default:
            return initialJSON
        }
    }

    /// A safe initial JSON literal, used before a value is seeded.
    var initialJSON: String {
        switch kind {
        case .slider(_, _, let initial, let decimals):
            return decimals == 0 ? "\(Int(initial.rounded()))" : "\(initial)"
        case .options(let opts, let initial):
            return "\"\(opts[min(initial, opts.count - 1)])\""
        case .toggle(let initial):
            return initial ? "true" : "false"
        }
    }
}

/// Value of one smart-filter parameter, matching `SmartFilterParamKind`.
enum ParamValue {
    case number(Double)
    case option(Int)
    case bool(Bool)
}

struct SmartFilterFamily: Identifiable {
    let id: String
    let title: String
    let filters: [SmartFilterKind]
}

/// One smart filter the library offers. `command` is the real `filter.*` id;
/// `params` drive both the UI and the JSON sent to the engine.
struct SmartFilterKind: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let command: String
    let params: [SmartFilterParam]
}

extension SmartFilterParam {
    static func slider(_ key: String, _ title: String, _ range: ClosedRange<Double>,
                       _ step: Double, _ initial: Double, _ decimals: Int = 0) -> SmartFilterParam {
        .init(key: key, title: title, kind: .slider(range: range, step: step,
                                                    initial: initial, decimals: decimals))
    }
    static func options(_ key: String, _ title: String, _ opts: [String], _ initial: Int = 0) -> SmartFilterParam {
        .init(key: key, title: title, kind: .options(opts, initial: initial))
    }
    static func toggle(_ key: String, _ title: String, _ initial: Bool = false) -> SmartFilterParam {
        .init(key: key, title: title, kind: .toggle(initial: initial))
    }
}

/// Every built-in filter in `crates/engine-core/src/filters.rs`, grouped by
/// family. All of them are verified to work as smart filters by
/// `mobile_all_builtin_filters_work_as_smart_filters` in Rust.
extension SmartFilterKind {
    static let families: [SmartFilterFamily] = [
        .init(id: "blur", title: "模糊", filters: [
            .init(id: "gaussianBlur", title: "高斯模糊", symbol: "drop.fill",
                  command: "filter.blur.gaussianBlur",
                  params: [.slider("radius", "半径", 0.1...40, 0.1, 4, 1)]),
            .init(id: "average", title: "平均", symbol: "circle.fill",
                  command: "filter.blur.average", params: []),
            .init(id: "blur", title: "模糊", symbol: "circle.dotted",
                  command: "filter.blur.blur", params: []),
            .init(id: "blurMore", title: "进一步模糊", symbol: "circle.dotted.fill",
                  command: "filter.blur.blurMore", params: []),
            .init(id: "boxBlur", title: "方框模糊", symbol: "square.fill",
                  command: "filter.blur.boxBlur",
                  params: [.slider("radius", "半径", 1...100, 1, 4)]),
            .init(id: "motionBlur", title: "动感模糊", symbol: "wind",
                  command: "filter.blur.motionBlur",
                  params: [.slider("angle", "角度", -360...360, 1, 0),
                           .slider("distance", "距离", 1...100, 1, 10)]),
            .init(id: "radialBlur", title: "径向模糊", symbol: "circle.circle",
                  command: "filter.blur.radialBlur",
                  params: [.slider("amount", "强度", 1...100, 1, 10),
                           .options("method", "方式", ["spin", "zoom"]),
                           .options("quality", "质量", ["draft", "good", "best"], 1),
                           .slider("centerX", "中心 X", 0...1, 0.05, 0.5, 2),
                           .slider("centerY", "中心 Y", 0...1, 0.05, 0.5, 2)]),
            .init(id: "surfaceBlur", title: "表面模糊", symbol: "square.stack.3d.up",
                  command: "filter.blur.surfaceBlur",
                  params: [.slider("radius", "半径", 1...100, 1, 5),
                           .slider("threshold", "阈值", 2...255, 1, 15)]),
        ]),
        .init(id: "sharpen", title: "锐化", filters: [
            .init(id: "sharpen", title: "锐化", symbol: "sharp.points",
                  command: "filter.sharpen.sharpen", params: []),
            .init(id: "sharpenMore", title: "进一步锐化", symbol: "sharp.points.fill",
                  command: "filter.sharpen.sharpenMore", params: []),
            .init(id: "sharpenEdges", title: "锐化边缘", symbol: "square.dashed",
                  command: "filter.sharpen.sharpenEdges", params: []),
            .init(id: "unsharpMask", title: "USM 锐化", symbol: "sharp.points",
                  command: "filter.sharpen.unsharpMask",
                  params: [.slider("amount", "强度", 1...300, 1, 50),
                           .slider("radius", "半径", 0.1...20, 0.1, 1, 1),
                           .slider("threshold", "阈值", 0...255, 1, 0)]),
            .init(id: "smartSharpen", title: "智能锐化", symbol: "wand.and.stars",
                  command: "filter.sharpen.smartSharpen",
                  params: [.slider("amount", "强度", 1...300, 1, 100),
                           .slider("radius", "半径", 0.1...32, 0.1, 1, 1),
                           .slider("reduceNoise", "减少杂色", 0...100, 1, 10)]),
        ]),
        .init(id: "noise", title: "杂色", filters: [
            .init(id: "despeckle", title: "去斑点", symbol: "dot.square",
                  command: "filter.noise.despeckle", params: []),
            .init(id: "addNoise", title: "添加杂色", symbol: "random",
                  command: "filter.noise.addNoise",
                  params: [.slider("amount", "强度", 1...100, 0.5, 12.5, 1),
                           .options("distribution", "分布", ["uniform", "gaussian"]),
                           .toggle("monochromatic", "单色"),
                           .slider("seed", "种子", 0...1000, 1, 0)]),
            .init(id: "median", title: "中间值", symbol: "chart.bar",
                  command: "filter.noise.median",
                  params: [.slider("radius", "半径", 1...50, 1, 2)]),
            .init(id: "dustAndScratches", title: "蒙尘与划痕", symbol: "sparkles",
                  command: "filter.noise.dustAndScratches",
                  params: [.slider("radius", "半径", 1...50, 1, 2),
                           .slider("threshold", "阈值", 0...255, 1, 10)]),
        ]),
        .init(id: "pixelate", title: "像素化", filters: [
            .init(id: "mosaic", title: "马赛克", symbol: "square.grid.3x3.fill",
                  command: "filter.pixelate.mosaic",
                  params: [.slider("cellSize", "单元格", 2...60, 1, 12)]),
        ]),
        .init(id: "stylize", title: "风格化", filters: [
            .init(id: "emboss", title: "浮雕", symbol: "square.on.circle",
                  command: "filter.stylize.emboss",
                  params: [.slider("angle", "角度", -180...180, 1, 135),
                           .slider("height", "高度", 1...50, 1, 3),
                           .slider("amount", "强度", 1...300, 1, 100)]),
            .init(id: "findEdges", title: "查找边缘", symbol: "square.dashed",
                  command: "filter.stylize.findEdges", params: []),
            .init(id: "solarize", title: "曝光过度", symbol: "circle.lefthalf.filled",
                  command: "filter.stylize.solarize", params: []),
        ]),
        .init(id: "distort", title: "扭曲", filters: [
            .init(id: "twirl", title: "旋转扭曲", symbol: "tornado",
                  command: "filter.distort.twirl",
                  params: [.slider("angle", "角度", -180...180, 1, 40)]),
            .init(id: "pinch", title: "挤压", symbol: "squeeze",
                  command: "filter.distort.pinch",
                  params: [.slider("amount", "强度", -100...100, 1, 50)]),
            .init(id: "spherize", title: "球面化", symbol: "circle.circle.fill",
                  command: "filter.distort.spherize",
                  params: [.slider("amount", "强度", -100...100, 1, 50),
                           .options("mode", "模式", ["normal", "horizontalOnly", "verticalOnly"])]),
            .init(id: "wave", title: "波浪", symbol: "waveform.path",
                  command: "filter.distort.wave",
                  params: [.slider("generators", "发生器", 1...20, 1, 3),
                           .slider("wavelengthMin", "波长最小", 1...100, 1, 10),
                           .slider("wavelengthMax", "波长最大", 2...200, 1, 80),
                           .slider("amplitudeMin", "振幅最小", 1...50, 1, 5),
                           .slider("amplitudeMax", "振幅最大", 1...100, 1, 20),
                           .options("type", "类型", ["sine", "triangle", "square"]),
                           .options("undefinedAreas", "边缘", ["wrap", "repeat"])]),
            .init(id: "ripple", title: "波纹", symbol: "ripple.wave",
                  command: "filter.distort.ripple",
                  params: [.slider("amount", "强度", -999...999, 10, 50),
                           .options("size", "大小", ["small", "medium", "large"], 1)]),
            .init(id: "polarCoordinates", title: "极坐标", symbol: "circle.grid.cross",
                  command: "filter.distort.polarCoordinates",
                  params: [.options("mode", "模式", ["rectangularToPolar", "polarToRectangular"])]),
        ]),
        .init(id: "other", title: "其它", filters: [
            .init(id: "highPass", title: "高反差保留", symbol: "chart.xyaxis.line",
                  command: "filter.other.highPass",
                  params: [.slider("radius", "半径", 0.1...100, 0.1, 10, 1)]),
            .init(id: "minimum", title: "最小值", symbol: "square.min",
                  command: "filter.other.minimum",
                  params: [.slider("radius", "半径", 0.2...50, 0.2, 2, 1),
                           .options("preserve", "保留", ["squareness", "roundness"])]),
            .init(id: "maximum", title: "最大值", symbol: "square.max",
                  command: "filter.other.maximum",
                  params: [.slider("radius", "半径", 0.2...50, 0.2, 2, 1),
                           .options("preserve", "保留", ["squareness", "roundness"])]),
            .init(id: "offset", title: "位移", symbol: "arrow.right",
                  command: "filter.other.offset",
                  params: [.slider("horizontal", "水平", -100...100, 1, 4),
                           .slider("vertical", "垂直", -100...100, 1, 4),
                           .options("undefinedAreas", "边缘", ["wrap", "repeat", "transparent"])]),
        ]),
    ]

    static let library: [SmartFilterKind] = families.flatMap { $0.filters }
}

/// Holds the coalesce key of one smart-filter drag so it stays one undo step,
/// like `DragKeyBox` in the adjustment panels.
private final class FilterDragKeyBox: ObservableObject {
    @Published var key = "filter.drag:\(UUID().uuidString)"
    private var lastTick = Date.distantPast
    func next() {
        key = "filter.drag:\(UUID().uuidString)"
        lastTick = Date()
    }
    /// A quiet spell separates one drag from the next, and merges a host's
    /// gesture-less ticks (accessibility adjust) into one step.
    func tick() {
        if Date().timeIntervalSince(lastTick) > 1.5 { next() }
        lastTick = Date()
    }
}

/// The data-driven panel for the four desktop tools in 4.3. `run` is the
/// host's command channel; it returns the engine's JSON reply or nil.
struct DesktopToolPanel: View {
    var tool: DesktopTool
    var run: (String, String) -> String?
    var hasSelection: Bool
    /// `layer.list` kind of the active layer. One-shot pixel commands do not
    /// apply to a group / text / adjustment layer, so the host passes it in and
    /// the tiles are disabled rather than reporting a refusal after a tap.
    /// Defaults to a pixel layer for hosts that have not wired it yet.
    var activeLayerKind: String = "raster"
    /// Host's document size readout, e.g. "800×600" (× is U+00D7 or U+00D7-like).
    var documentSize: String
    /// When set, start with this family's filters in view (马赛克 → 像素化族).
    var focusFamily: String? = nil

    @StateObject private var dragKey = FilterDragKeyBox()
    @State private var status = ""
    @State private var selectedFilter: String = {
        if let family = SmartFilterKind.families.first(where: { $0.id == "blur" }) {
            return family.filters[0].id
        }
        return SmartFilterKind.library[0].id
    }()
    /// The filter currently applied to the smart layer (nil = not converted yet).
    /// Switching to a different filter deletes the old one and adds the new;
    /// changing params of the same filter uses setParams so it never stacks.
    @State private var appliedFilter: String? = nil
    /// Per-filter live parameter values.
    @State private var values: [String: ParamValue] = {
        var seed: [String: ParamValue] = [:]
        for kind in SmartFilterKind.library {
            for p in kind.params {
                switch p.kind {
                case .slider(_, _, let initial, _): seed["\(kind.id).\(p.key)"] = .number(initial)
                case .options(_, let initial): seed["\(kind.id).\(p.key)"] = .option(initial)
                case .toggle(let initial): seed["\(kind.id).\(p.key)"] = .bool(initial)
                }
            }
        }
        return seed
    }()

    /// The engine calls these "pixel layer"; `layer.list` spells it `raster`.
    /// Case-insensitive so a host forwarding `Raster` works too.
    private var pixelCommandsEnabled: Bool {
        let kind = activeLayerKind.lowercased()
        return kind == "raster" || kind == "pixel"
    }

    private var currentFilter: SmartFilterKind {
        SmartFilterKind.library.first(where: { $0.id == selectedFilter }) ?? SmartFilterKind.library[0]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch tool {
            case .smartFilter: smartFilterBody
            case .correction: correctionBody
            case .contentAware: contentAwareBody
            case .perspective: perspectiveBody
            }
            if !status.isEmpty {
                Text(status)
                    .font(.system(size: 10.5))
                    .foregroundColor(MobileStyle.chromeSecondary)
                    .accessibilityIdentifier("desktop.status")
            }
        }
        .editorPanel()
    }

    // MARK: - Smart filters

    /// The family currently shown; a 马赛克 entry starts on the pixelate family.
    @State private var activeFamily: String = "blur"

    private var shownFamily: SmartFilterFamily {
        SmartFilterKind.families.first(where: { $0.id == activeFamily })
            ?? SmartFilterKind.families[0]
    }

    private var smartFilterBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Parameters first, the filter tiles below them and the family
            // switch pinned at the bottom: sliders and switches stay at the
            // top, the way the reference editor stacks them. A filter with
            // many parameters scrolls here instead of running off the phone.
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(currentFilter.params) { param in
                        paramView(param)
                    }
                    PanelStrip {
                        ForEach(shownFamily.filters) { kind in
                            PanelTile(title: kind.title, symbol: kind.symbol,
                                      isSelected: selectedFilter == kind.id) {
                                chooseFilter(kind)
                            }
                            .accessibilityIdentifier("filter.kind.\(kind.id)")
                        }
                    }
                }
            }
            .frame(height: smartFilterScrollHeight)
            // Family strip: 模糊 / 锐化 / 杂色 / 像素化 / 风格化 / 扭曲 / 其它.
            PanelStrip {
                ForEach(SmartFilterKind.families) { family in
                    PanelTile(title: family.title, symbol: nil,
                              isSelected: activeFamily == family.id) {
                        activeFamily = family.id
                    }
                    .accessibilityIdentifier("filter.family.\(family.id)")
                }
            }
        }
        .onAppear {
            if let f = focusFamily,
               let family = SmartFilterKind.families.first(where: { $0.id == f }) {
                activeFamily = f
                // Select that family's first filter so its params render.
                selectedFilter = family.filters[0].id
            }
        }
    }

    /// Height of the scrolling part: one row of filter tiles plus the selected
    /// filter's parameter rows. Capped so a long list (波浪 has seven) scrolls
    /// rather than taking the whole screen.
    private var smartFilterScrollHeight: CGFloat {
        var height: CGFloat = 56
        for param in currentFilter.params {
            switch param.kind {
            case .slider: height += 50
            case .options: height += 78
            case .toggle: height += 44
            }
        }
        height += CGFloat(currentFilter.params.count) * 6
        return min(height, 230)
    }

    @ViewBuilder
    private func paramView(_ param: SmartFilterParam) -> some View {
        let key = "\(currentFilter.id).\(param.key)"
        switch param.kind {
        case .slider(let range, let step, let initial, let decimals):
            let binding = Binding<Double>(
                get: {
                    if case .number(let n) = values[key] { return n }
                    return initial
                },
                set: {
                    values[key] = .number($0)
                    // Drag ticks arrive here, not in onEditingChanged; commit
                    // each tick so the filter actually changes. The shared
                    // coalesce key folds the whole drag into one undo step.
                    dragKey.tick()
                    commitFilter(currentFilter)
                }
            )
            PanelSliderRow(
                title: param.title, value: binding, range: range, step: step,
                text: decimals == 0 ? "\(Int(binding.wrappedValue.rounded()))"
                                    : String(format: "%.\(decimals)f", binding.wrappedValue),
                reset: {
                    values[key] = .number(initial)
                    dragKey.next()
                    commitFilter(currentFilter)
                },
                onEditingChanged: { editing in if editing { dragKey.next() } }
            )
            .accessibilityIdentifier("filter.slider.\(param.key)")
        case .options(let opts, let initial):
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 2) {
                    ForEach(Array(opts.enumerated()), id: \.offset) { idx, label in
                        PanelTile(title: label, symbol: nil,
                                  isSelected: optionIndex(key, fallback: initial) == idx) {
                            values[key] = .option(idx)
                            dragKey.next()
                            commitFilter(currentFilter)
                        }
                        .accessibilityIdentifier("filter.option.\(param.key).\(idx)")
                    }
                }
                Text(param.title).font(.system(size: 10))
                    .foregroundColor(MobileStyle.chromeSecondary)
            }
        case .toggle(let initial):
            Toggle(param.title, isOn: Binding<Bool>(
                get: {
                    if case .bool(let b) = values[key] { return b }
                    return initial
                },
                set: { values[key] = .bool($0); dragKey.next(); commitFilter(currentFilter) }
            ))
            .accessibilityIdentifier("filter.toggle.\(param.key)")
        }
    }

    private func optionIndex(_ key: String, fallback: Int) -> Int {
        if case .option(let i) = values[key] { return i }
        return fallback
    }

    private func chooseFilter(_ kind: SmartFilterKind) {
        selectedFilter = kind.id
        dragKey.next()
        // A different filter kind replaces the current one; a parameterless one
        // is re-added on every tap; a same-kind parametric filter just updates
        // params. None of these re-convert the layer.
        let replace = appliedFilter != nil && (appliedFilter != kind.id || kind.params.isEmpty)
        if replace {
            let del = run("layer.smartFilter.delete", "{\"index\":0}") ?? ""
            if !ok(del) { status = "替换滤镜失败：\(humanError(del))"; return }
            appliedFilter = nil
        }
        commitFilter(kind)
    }

    private func commitFilter(_ kind: SmartFilterKind) {
        let needsAdd = appliedFilter == nil
        if needsAdd {
            // Conversion is best effort. A layer that is already a smart object
            // refuses it — and that refusal is the state this needs, not a
            // failure, so it must not reach the user. The filter command below
            // decides whether the tap actually worked.
            _ = run("filter.convertForSmartFilters", "{}")
        }
        var keys: [String: String] = [:]
        for p in kind.params {
            let v = values["\(kind.id).\(p.key)"] ?? initialValue(p)
            keys[p.key] = p.json(v)
        }
        let params = object(keys)
        // A filter with no params still needs its command run once to be added.
        let cmd = needsAdd || kind.params.isEmpty ? kind.command : "layer.smartFilter.setParams"
        let payload = cmd == "layer.smartFilter.setParams" ? wrapSetParams(params) : params
        let reply = run(cmd, payload) ?? ""
        guard ok(reply) else {
            status = "\(kind.title)失败：\(humanError(reply))"
            return
        }
        appliedFilter = kind.id
        status = ""
    }

    private func initialValue(_ p: SmartFilterParam) -> ParamValue {
        switch p.kind {
        case .slider(_, _, let initial, _): return .number(initial)
        case .options(_, let initial): return .option(initial)
        case .toggle(let initial): return .bool(initial)
        }
    }

    /// setParams targets the one filter on this smart layer. The engine expects
    /// the filter's own arguments nested under `params`, with index/coalesce
    /// alongside it — flattening them makes the command reject every param.
    private func wrapSetParams(_ params: String) -> String {
        "{\"index\":0,\"params\":\(params),\"coalesce\":\"\(dragKey.key)\"}"
    }

    // MARK: - One-shot corrections

    private var correctionBody: some View {
        PanelStrip {
            PanelTile(title: "去色", symbol: "circle.lefthalf.filled", isEnabled: pixelCommandsEnabled) {
                applyCorrection("image.adjustments.desaturate", "去色")
            }
            .accessibilityIdentifier("correction.desaturate")
            PanelTile(title: "均衡", symbol: "chart.bar.fill", isEnabled: pixelCommandsEnabled) {
                applyCorrection("image.adjustments.equalize", "均衡")
            }
            .accessibilityIdentifier("correction.equalize")
            PanelTile(title: "阴影高光", symbol: "sun.min", isEnabled: pixelCommandsEnabled) {
                applyCorrection("image.adjustments.shadowsHighlights", "阴影高光",
                                "{\"shadowAmount\":80,\"blackClip\":0,\"whiteClip\":0}")
            }
            .accessibilityIdentifier("correction.shadowsHighlights")
            PanelTile(title: "替换颜色", symbol: "paintbrush.fill", isEnabled: pixelCommandsEnabled) {
                applyCorrection("image.adjustments.replaceColor", "替换颜色",
                                "{\"color\":\"#4d66cc\",\"fuzziness\":200,\"hue\":90,\"saturation\":30}")
            }
            .accessibilityIdentifier("correction.replaceColor")
            PanelTile(title: "匹配颜色", symbol: "arrow.triangle.2.circlepath", isEnabled: pixelCommandsEnabled) {
                applyCorrection("image.adjustments.matchColor", "匹配颜色",
                                "{\"neutralize\":true,\"intensity\":50}")
            }
            .accessibilityIdentifier("correction.matchColor")
        }
    }

    private func applyCorrection(_ command: String, _ title: String, _ params: String = "{}") {
        let reply = run(command, params) ?? ""
        // Success stays silent: the canvas is the confirmation. A refusal is
        // the only thing worth a line, and it never names the engine command.
        status = ok(reply) ? "" : "\(title)失败：\(humanError(reply))"
    }

    // MARK: - Content-Aware Fill

    private var contentAwareBody: some View {
        PanelStrip {
            PanelTile(title: "自动消除", symbol: "wand.and.stars",
                      isEnabled: hasSelection && pixelCommandsEnabled) {
                applyContentAware()
            }
            .accessibilityIdentifier("contentAware.apply")
        }
    }

    private func applyContentAware() {
        let reply = run("edit.contentAwareFill", "{\"sampling\":\"auto\",\"output\":\"new\"}") ?? ""
        status = ok(reply) ? "" : "消除失败：\(errorText(reply) ?? "请先建立选区")"
    }

    // MARK: - Perspective crop

    @State private var perspectiveW: Double = 160
    @State private var perspectiveH: Double = 120

    private var perspectiveBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            PanelSliderRow(title: "输出宽", value: $perspectiveW, range: 32...1024, step: 1,
                           text: "\(Int(perspectiveW))")
                .accessibilityIdentifier("perspective.width")
            PanelSliderRow(title: "输出高", value: $perspectiveH, range: 32...1024, step: 1,
                           text: "\(Int(perspectiveH))")
                .accessibilityIdentifier("perspective.height")
            PanelStrip {
                PanelTile(title: "梯形矫正", symbol: "square.on.square", isEnabled: pixelCommandsEnabled) {
                    applyPerspective(skew: 0.12)
                }
                .accessibilityIdentifier("perspective.apply")
                PanelTile(title: "强梯形", symbol: "rectangle.badge.xmark", isEnabled: pixelCommandsEnabled) {
                    applyPerspective(skew: 0.22)
                }
                .accessibilityIdentifier("perspective.apply.strong")
            }
        }
    }

    /// Parse the host's "WxH" / "W×H" readout into pixels.
    private var docPixels: (Double, Double)? {
        let parts = documentSize.split(whereSeparator: { !$0.isNumber })
        guard parts.count >= 2,
              let w = Double(parts[0]), let h = Double(parts[1]), w > 0, h > 0 else { return nil }
        return (w, h)
    }

    private func applyPerspective(skew: Double) {
        guard let (w, h) = docPixels else {
            status = "透视失败：请先打开图像"
            return
        }
        let dx = w * skew, dy = h * skew
        let corners = "[[\(fmt(dx)),\(fmt(dy))],[\(fmt(w - dx)),\(fmt(h * skew * 0.5))],[\(fmt(w - dx * 0.8)),\(fmt(h - dy))],[\(fmt(dx * 0.8)),\(fmt(h - dy * 0.6))]]"
        let params = "{\"corners\":\(corners),\"width\":\(Int(perspectiveW)),\"height\":\(Int(perspectiveH))}"
        let reply = run("image.perspectiveCrop", params) ?? ""
        status = ok(reply) ? "" : "透视失败：\(humanError(reply))"
    }

    private func fmt(_ v: Double) -> String { String(format: "%.1f", v) }

    // MARK: - JSON helpers

    private func ok(_ reply: String) -> Bool { reply.contains("\"ok\":true") }

    private func object(_ keys: [String: String]) -> String {
        let body = keys.map { "\"\($0.key)\":\($0.value)" }.joined(separator: ",")
        return "{\(body)}"
    }

    private func jsonObj(_ s: String) -> [String: JSONValue]? {
        guard let data = s.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var out: [String: JSONValue] = [:]
        for (k, v) in root {
            if let n = v as? NSNumber { out[k] = .number(n.doubleValue) }
            else if let str = v as? String { out[k] = .string(str) }
        }
        return out
    }

    private func stringify(_ root: [String: JSONValue]) -> String {
        let body = root.map { k, v -> String in
            switch v {
            case .number(let n): return "\"\(k)\":\(n)"
            case .string(let s): return "\"\(k)\":\"\(s)\""
            }
        }.joined(separator: ",")
        return "{\(body)}"
    }

    private enum JSONValue {
        case number(Double)
        case string(String)
    }

    private func errorText(_ reply: String?) -> String? {
        guard let reply, let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = root["error"] as? String, !error.isEmpty else { return nil }
        return error
    }

    /// Engine refusals arrive with a `command \`id\` is not available right now: `
    /// wrapper written for automation. A panel shows the reason only, never the
    /// command id.
    private func humanError(_ reply: String?) -> String {
        var text = errorText(reply) ?? "请选择有像素的图层"
        if let at = text.range(of: "is not available right now: ") {
            text = String(text[at.upperBound...])
        }
        // The engine names the layer kind in English ("active layer is a Group
        // layer, not a pixel layer"). A panel says what the user can do instead.
        if text.contains("not a pixel layer") { return "请选择一个像素图层" }
        if text.contains("no active layer") { return "请先选择一个图层" }
        if text.contains("no document open") { return "请先打开一张照片" }
        return text
    }
}
