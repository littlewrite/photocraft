import SwiftUI

/// One of the desktop adjustment layers exposed under 调色 › 细节. The data here
/// mirrors the engine's `layer.newAdjustmentLayer.<kind>` / `layer.setAdjustment`
/// parameter sets (see `crates/engine-core/src/adjust_params.rs` and
/// `cmd/adjust_cmds.rs`). Every entry creates a real, re-editable adjustment
/// layer through the same command path as 光效/色彩; the panel never writes pixels
/// itself and never fakes a result.
///
/// The `shape` decides which shared control renders it:
///   - `.oneShot`  — a single tile; one tap creates one layer (`invert`).
///   - `.single`   — one slider over a scalar parameter (threshold, posterize).
///   - `.channels` — several sliders, one per colour channel, kept as a group.
///   - `.presets`  — preset tiles; picking one creates or edits the same layer.
struct AdjDetailKind: Identifiable, Hashable {
    let id: String           // engine kind, e.g. "blackWhite"
    let title: String
    let symbol: String
    let shape: Shape

    enum Shape: Hashable {
        case oneShot
        case single(Param)
        case channels([Param])
        case presets([Preset])
    }

    /// A single scalar parameter of an adjustment, with the engine's key and
    /// accepted range. `step`/`decimals` are presentation only.
    struct Param: Hashable {
        let key: String
        let title: String
        let range: ClosedRange<Double>
        let step: Double
        let decimals: Int
        /// Engine default when the layer is first created.
        let initial: Double

        func text(_ value: Double) -> String {
            let shown = String(format: "%.\(decimals)f", value)
            return value > 0 ? "+\(shown)" : shown
        }
    }

    /// A named starting point rendered as a tile. `params` are the engine
    /// parameters that select it; empty means the neutral adjustment.
    struct Preset: Hashable {
        let title: String
        let symbol: String?
        let params: [String: String]
    }

    var command: String { "layer.newAdjustmentLayer.\(id)" }
}

/// The 11 adjustment layers the desktop has and the mobile 细节 group now
/// exposes. Order is the order they appear in the strip.
enum AdjDetailKinds {
    static let all: [AdjDetailKind] = [
        // One-shot: no parameters.
        AdjDetailKind(id: "invert", title: "反相", symbol: "circle.lefthalf.filled.stripe",
                      shape: .oneShot),
        // Single scalar.
        AdjDetailKind(id: "threshold", title: "阈值", symbol: "circle.lefthalf.filled",
                      shape: .single(.init(key: "level", title: "色阶", range: 1...255,
                                           step: 1, decimals: 0, initial: 128))),
        AdjDetailKind(id: "posterize", title: "色调分离", symbol: "square.grid.3x3",
                      shape: .single(.init(key: "levels", title: "色阶数", range: 2...255,
                                           step: 1, decimals: 0, initial: 4))),
        // Multi-channel: Black & White's six hue weights (per adjust_params.rs).
        AdjDetailKind(id: "blackWhite", title: "黑白", symbol: "circle.lefthalf.filled",
                      shape: .channels([
                        .init(key: "reds", title: "红", range: -200...300, step: 1, decimals: 0, initial: 40),
                        .init(key: "yellows", title: "黄", range: -200...300, step: 1, decimals: 0, initial: 60),
                        .init(key: "greens", title: "绿", range: -200...300, step: 1, decimals: 0, initial: 40),
                        .init(key: "cyans", title: "青", range: -200...300, step: 1, decimals: 0, initial: 60),
                        .init(key: "blues", title: "蓝", range: -200...300, step: 1, decimals: 0, initial: 20),
                        .init(key: "magentas", title: "洋红", range: -200...300, step: 1, decimals: 0, initial: 80),
                      ])),
        // Selective Color: the dialog edits one colour range at a time. The
        // engine accepts the single-range form (`colors` + cyan/magenta/..).
        AdjDetailKind(id: "selectiveColor", title: "可选颜色", symbol: "paintpalette",
                      shape: .presets(Self.selectiveRanges)),
        // Channel Mixer: monochrome is the common mobile case, one grey row.
        AdjDetailKind(id: "channelMixer", title: "通道混合器", symbol: "slider.horizontal.3",
                      shape: .channels(Self.mixerChannels)),
        // Preset looks. Photo Filter uses the engine's preset ids; Gradient
        // Map uses explicit stops; Color Lookup uses the built-in LUT ids that
        // the 滤镜 group already relies on.
        AdjDetailKind(id: "photoFilter", title: "照片滤镜", symbol: "camera.filters",
                      shape: .presets([
                        .init(title: "原图", symbol: "circle.slash", params: ["density": "0"]),
                        .init(title: "暖色", symbol: "sun.max", params: ["filter": "\"warming85\"", "density": "25"]),
                        .init(title: "冷色", symbol: "snowflake", params: ["filter": "\"cooling80\"", "density": "25"]),
                        .init(title: "褐色", symbol: "leaf", params: ["filter": "\"sepia\"", "density": "30"]),
                      ])),
        AdjDetailKind(id: "gradientMap", title: "渐变映射", symbol: "chart.xyaxis.line",
                      shape: .presets([
                        .init(title: "黑白", symbol: "circle.lefthalf.filled",
                              params: ["stops": "[[0,\"#000000\"],[1,\"#ffffff\"]]"]),
                        .init(title: "棕褐", symbol: "leaf",
                              params: ["stops": "[[0,\"#2b1a0e\"],[1,\"#e8c896\"]]"]),
                        .init(title: "蓝调", symbol: "drop",
                              params: ["stops": "[[0,\"#0a1a3a\"],[1,\"#9fc4e8\"]]"]),
                      ])),
        AdjDetailKind(id: "colorLookup", title: "颜色查找", symbol: "square.on.circle",
                      shape: .presets([
                        .init(title: "原图", symbol: "circle.slash", params: ["lut": "\"none\""]),
                        .init(title: "暖阳", symbol: "sun.max", params: ["lut": "\"warm\""]),
                        .init(title: "冷调", symbol: "snowflake", params: ["lut": "\"cool\""]),
                        .init(title: "青橙", symbol: "drop", params: ["lut": "\"tealOrange\""]),
                      ])),
        // Curves and Levels: preset curves only in this batch (see 4.2 of
        // editor-interaction.md). Full control-point editing is a pending
        // decision; these tiles still create real, editable adjustment layers.
        AdjDetailKind(id: "levels", title: "色阶", symbol: "chart.bar.fill",
                      shape: .presets([
                        .init(title: "原图", symbol: "circle.slash", params: [:]),
                        .init(title: "提亮", symbol: "sun.max", params: ["gamma": "1.4"]),
                        .init(title: "压暗", symbol: "moon", params: ["gamma": "0.7"]),
                        .init(title: "增对比", symbol: "circle.lefthalf.filled",
                              params: ["inBlack": "30", "inWhite": "225"]),
                      ])),
        AdjDetailKind(id: "curves", title: "曲线", symbol: "chart.xyaxis.line",
                      shape: .presets([
                        .init(title: "原图", symbol: "circle.slash", params: [:]),
                        .init(title: "S 曲线", symbol: "chart.xyaxis.line",
                              params: ["points": "[[0,0],[64,48],[192,208],[255,255]]"]),
                        .init(title: "提亮", symbol: "sun.max",
                              params: ["points": "[[0,0],[128,176],[255,255]]"]),
                        .init(title: "压暗", symbol: "moon",
                              params: ["points": "[[0,0],[128,80],[255,255]]"]),
                      ])),
    ]

    /// The nine Selective Color ranges; each tile picks one range with neutral
    /// CMYK values, then the four sliders edit that range on the same layer.
    static let selectiveRanges: [AdjDetailKind.Preset] = [
        .init(title: "红", symbol: nil, params: ["colors": "\"reds\""]),
        .init(title: "黄", symbol: nil, params: ["colors": "\"yellows\""]),
        .init(title: "绿", symbol: nil, params: ["colors": "\"greens\""]),
        .init(title: "青", symbol: nil, params: ["colors": "\"cyans\""]),
        .init(title: "蓝", symbol: nil, params: ["colors": "\"blues\""]),
        .init(title: "洋红", symbol: nil, params: ["colors": "\"magentas\""]),
        .init(title: "白", symbol: nil, params: ["colors": "\"whites\""]),
        .init(title: "中性", symbol: nil, params: ["colors": "\"neutrals\""]),
        .init(title: "黑", symbol: nil, params: ["colors": "\"blacks\""]),
    ]

    /// Channel Mixer's grey output row (red/green/blue percentages).
    static let mixerChannels: [AdjDetailKind.Param] = [
        .init(key: "red", title: "红", range: -200...200, step: 1, decimals: 0, initial: 100),
        .init(key: "green", title: "绿", range: -200...200, step: 1, decimals: 0, initial: 0),
        .init(key: "blue", title: "蓝", range: -200...200, step: 1, decimals: 0, initial: 0),
    ]

    /// The four CMYK channels of Selective Color, as engine keys.
    static let selectiveChannels: [AdjDetailKind.Param] = [
        .init(key: "cyan", title: "青", range: -100...100, step: 1, decimals: 0, initial: 0),
        .init(key: "magenta", title: "洋红", range: -100...100, step: 1, decimals: 0, initial: 0),
        .init(key: "yellow", title: "黄", range: -100...100, step: 1, decimals: 0, initial: 0),
        .init(key: "black", title: "黑", range: -100...100, step: 1, decimals: 0, initial: 0),
    ]
}

/// Holds the coalesce key of the current detail drag, like `DragKeyBox` but for
/// the 细节 panel. One class so every binding setter sees the gesture's key.
final class DetailDragKey {
    var current: String?
    var kind: String?
    var open = false
    var dirty = false
    var lastTick = Date.distantPast
    var lastSend = Date.distantPast

    func start() {
        current = "adj.detail:\(UUID().uuidString)"
        lastTick = Date()
        lastSend = .distantPast
    }
}

/// 调色 › 细节: a strip of the 11 desktop adjustment layers. Selecting a tile
/// opens its parameter surface; every edit goes through `run` as a real engine
/// command. The panel keeps layer ids returned by the engine, not document state.
struct DetailAdjustPanel: View {
    /// Runs one command, returns the full `{"ok":…,"result":…}` reply.
    var run: (String, String) -> String?
    var appliesToSelection: Bool = false

    @State private var selected: AdjDetailKind = AdjDetailKinds.all[0]
    @State private var layerIDs: [String: Int] = [:]
    /// Current value of each `kind.key` parameter.
    @State private var values: [String: Double] = [:]
    /// Current preset per kind, `kind.id` -> (title, engine params). Kept so a
    /// later slider edit (Selective Color's CMYK rows) can merge the chosen
    /// range back into the update.
    @State private var presets: [String: (title: String, params: [String: String])] = [:]
    @State private var status = ""
    @State private var drag = DetailDragKey()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if appliesToSelection {
                SelectionScopeBadge()
            }
            // The parameter surface stays at the top and the kind switch sits
            // at the bottom of the panel, next to the category row: sliders and
            // switches on top, the switcher in the foot tree. Channels with six
            // sliders scroll here rather than pushing the switch off the phone.
            ScrollView(.vertical, showsIndicators: false) {
                surface(for: selected)
            }
            .frame(height: surfaceHeight)
            if !status.isEmpty {
                Text(status)
                    .font(.system(size: 10.5))
                    .foregroundColor(MobileStyle.chromeSecondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("detail.status")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(AdjDetailKinds.all) { kind in
                        PanelTile(title: kind.title, symbol: kind.symbol,
                                  isSelected: kind.id == selected.id) {
                            selected = kind
                        }
                        .accessibilityIdentifier("detail.kind.\(kind.id)")
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .editorPanel()
    }

    /// Height the selected kind's surface asks for. Presets and single values
    /// fit in one row; channel rows are capped so the panel scrolls instead of
    /// growing past the canvas.
    private var surfaceHeight: CGFloat {
        switch selected.shape {
        case .oneShot:
            return 52
        case .single:
            return 50
        case .channels(let channels):
            return min(CGFloat(channels.count) * 50, 200)
        case .presets:
            return 70
        }
    }

    @ViewBuilder
    private func surface(for kind: AdjDetailKind) -> some View {
        switch kind.shape {
        case .oneShot:
            HStack(spacing: 8) {
                Button(action: { oneShot(kind) }) {
                    Label("应用\(kind.title)", systemImage: kind.symbol)
                }
                .buttonStyle(.borderedProminent)
                .tint(MobileStyle.accent)
                .accessibilityIdentifier("detail.apply.\(kind.id)")
                Spacer(minLength: 0)
            }
        case .single(let param):
            PanelSliderRow(title: param.title,
                           value: binding(kind, param),
                           range: param.range, step: param.step,
                           text: param.text(value(kind, param)),
                           reset: { reset(kind, param) },
                           onEditingChanged: { editingChanged(kind, $0) })
                .accessibilityIdentifier("detail.slider.\(param.key)")
        case .channels(let params):
            VStack(spacing: 2) {
                ForEach(params, id: \.key) { param in
                    PanelSliderRow(title: param.title,
                                   value: binding(kind, param),
                                   range: param.range, step: param.step,
                                   text: param.text(value(kind, param)),
                                   reset: { reset(kind, param) },
                                   onEditingChanged: { editingChanged(kind, $0) })
                        .accessibilityIdentifier("detail.slider.\(param.key)")
                }
            }
        case .presets(let presets):
            presetStrip(kind, presets)
            if kind.id == "selectiveColor" {
                VStack(spacing: 2) {
                    ForEach(AdjDetailKinds.selectiveChannels, id: \.key) { param in
                        PanelSliderRow(title: param.title,
                                       value: binding(kind, param),
                                       range: param.range, step: param.step,
                                       text: param.text(value(kind, param)),
                                       reset: { reset(kind, param) },
                                       onEditingChanged: { editingChanged(kind, $0) })
                            .accessibilityIdentifier("detail.slider.\(param.key)")
                    }
                }
            }
        }
    }

    private func presetStrip(_ kind: AdjDetailKind, _ items: [AdjDetailKind.Preset]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(items, id: \.title) { preset in
                    PanelTile(title: preset.title, symbol: preset.symbol,
                              isSelected: presets[kind.id]?.title == preset.title) {
                        applyPreset(kind, preset)
                    }
                    .accessibilityIdentifier("detail.preset.\(preset.title)")
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: - Values and bindings

    private func key(_ kind: AdjDetailKind, _ param: AdjDetailKind.Param) -> String {
        "\(kind.id).\(param.key)"
    }

    private func value(_ kind: AdjDetailKind, _ param: AdjDetailKind.Param) -> Double {
        values[key(kind, param)] ?? param.initial
    }

    private func binding(_ kind: AdjDetailKind, _ param: AdjDetailKind.Param) -> Binding<Double> {
        Binding(get: { value(kind, param) },
                set: { set(kind, param, $0) })
    }

    private func set(_ kind: AdjDetailKind, _ param: AdjDetailKind.Param, _ newValue: Double) {
        if value(kind, param) == newValue { return }
        values[key(kind, param)] = newValue
        let now = Date()
        if drag.current == nil || (!drag.open && now.timeIntervalSince(drag.lastTick) > 1.5) {
            drag.start()
        }
        drag.lastTick = now
        drag.kind = kind.id
        drag.dirty = true
        if now.timeIntervalSince(drag.lastSend) >= 0.25 { flush() }
    }

    private func reset(_ kind: AdjDetailKind, _ param: AdjDetailKind.Param) {
        values[key(kind, param)] = param.initial
        let params = paramMap(kind)
        if layerIDs[kind.id] != nil {
            apply(kind, params: params, key: "adj.detail:\(UUID().uuidString)")
        }
    }

    private func editingChanged(_ kind: AdjDetailKind, _ editing: Bool) {
        if editing {
            if !drag.open { drag.start() }
            drag.open = true
        } else {
            #if os(Android)
            if drag.dirty { flush() }
            #endif
            flush()
            drag.open = false
            // Keep the key: an accessibility adjust reports no gesture, so
            // clearing here would split it into an undo step per sample. The
            // quiet-spell rule in `set` separates two gestures.
        }
    }

    private func flush() {
        guard drag.dirty, let kindID = drag.kind, let key = drag.current,
              let kind = AdjDetailKinds.all.first(where: { $0.id == kindID }) else { return }
        drag.dirty = false
        drag.lastSend = Date()
        apply(kind, params: paramMap(kind), key: key)
    }

    // MARK: - Engine commands

    private func paramMap(_ kind: AdjDetailKind) -> [String: String] {
        var out: [String: String] = [:]
        let params: [AdjDetailKind.Param]
        switch kind.shape {
        case .single(let p): params = [p]
        case .channels(let ps): params = ps
        case .presets: params = kind.id == "selectiveColor" ? AdjDetailKinds.selectiveChannels : []
        case .oneShot: params = []
        }
        for p in params {
            let v = value(kind, p)
            out[p.key] = p.decimals == 0 ? "\(Int(v.rounded()))" : "\(v)"
        }
        // Selective Color's dialog form needs the chosen range alongside the
        // four CMYK values, otherwise the engine cannot find the row to edit.
        if kind.id == "selectiveColor" {
            for (key, val) in presets[kind.id]?.params ?? [:] { out[key] = val }
        }
        // Channel Mixer's monochrome output row is `gray`, an RGB mixer row of
        // four percentages [red, green, blue, constant]. The three sliders are
        // that row's input weights; the colour output rows keep their defaults.
        if kind.id == "channelMixer" {
            let r = Int(value(kind, AdjDetailKinds.mixerChannels[0]).rounded())
            let g = Int(value(kind, AdjDetailKinds.mixerChannels[1]).rounded())
            let b = Int(value(kind, AdjDetailKinds.mixerChannels[2]).rounded())
            out.removeValue(forKey: "red")
            out.removeValue(forKey: "green")
            out.removeValue(forKey: "blue")
            out["gray"] = "[\(r),\(g),\(b),0]"
            out["monochrome"] = "true"
        }
        return out
    }

    private func oneShot(_ kind: AdjDetailKind) {
        let key = "adj.detail:\(UUID().uuidString)"
        create(kind, params: extra(kind, [:]), key: key)
    }

    private func applyPreset(_ kind: AdjDetailKind, _ preset: AdjDetailKind.Preset) {
        presets[kind.id] = (title: preset.title, params: preset.params)
        let key = "adj.detail:\(UUID().uuidString)"
        apply(kind, params: extra(kind, preset.params), key: key)
    }

    /// Selection masking, shared with 光效/色彩.
    private func extra(_ kind: AdjDetailKind, _ params: [String: String]) -> [String: String] {
        var out = params
        if appliesToSelection { out["keepSelection"] = "true" }
        return out
    }

    private func apply(_ kind: AdjDetailKind, params: [String: String], key: String) {
        if let id = layerIDs[kind.id] {
            var p = params
            p["layer"] = "\(id)"
            p["coalesce"] = "\"\(key)\""
            let reply = run("layer.setAdjustment", object(p)) ?? ""
            status = reply.contains("\"ok\":true")
                ? ""
                : "\(kind.title)失败：" + (Self.errorText(reply) ?? "无回复")
            return
        }
        create(kind, params: params, key: key)
    }

    private func create(_ kind: AdjDetailKind, params: [String: String], key: String) {
        var p = params
        p["name"] = "\"\(kind.title)\""
        p["coalesce"] = "\"\(key)\""
        guard let reply = run(kind.command, object(p)), let id = Self.layerID(from: reply) else {
            status = "无法创建\(kind.title)调整图层"
            return
        }
        layerIDs[kind.id] = id
        status = ""
    }

    private func object(_ fields: [String: String]) -> String {
        "{" + fields.map { "\(pcJsonString($0.key)):\($0.value)" }.joined(separator: ",") + "}"
    }

    static func layerID(from reply: String) -> Int? {
        guard let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = root["result"] as? [String: Any],
              let id = result["layer"] as? Int else { return nil }
        return id
    }

    static func errorText(_ reply: String) -> String? {
        guard let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = root["error"] as? String, !error.isEmpty else { return nil }
        return error
    }
}
