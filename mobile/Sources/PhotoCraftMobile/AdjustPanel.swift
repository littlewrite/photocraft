import SwiftUI

/// One row of the adjustments sheet. Each field belongs to an engine
/// adjustment layer group; a group's layer is created the first time one of
/// its sliders moves, so opening the sheet leaves no history behind.
enum AdjField: String, CaseIterable {
    case brightness
    case contrast
    case exposure
    case offset
    case hue
    case saturation
    case lightness
    case vibrance
    case temperature
    case tint

    var group: String {
        switch self {
        case .brightness, .contrast: return "bc"
        case .exposure, .offset: return "exposure"
        case .hue, .saturation, .lightness: return "hsl"
        case .vibrance: return "vib"
        case .temperature, .tint: return "wb"
        }
    }

    var title: String {
        switch self {
        case .brightness: return "亮度"
        case .contrast: return "对比度"
        case .exposure: return "曝光"
        case .offset: return "补光"
        case .hue: return "色相"
        case .saturation: return "饱和度"
        case .lightness: return "明度"
        case .vibrance: return "鲜艳度"
        case .temperature: return "色温"
        case .tint: return "色调"
        }
    }

    /// The parameter strip's icon. The strip mirrors the reference editor:
    /// one slider at a time, chosen from icon+label tiles.
    var symbol: String {
        switch self {
        case .brightness: return "sun.max"
        case .contrast: return "circle.lefthalf.filled"
        case .exposure: return "camera.aperture"
        case .offset: return "lightbulb"
        case .hue: return "paintpalette"
        case .saturation: return "drop"
        case .lightness: return "circle.righthalf.filled"
        case .vibrance: return "sparkles"
        case .temperature: return "thermometer"
        case .tint: return "eyedropper.halffull"
        }
    }

    var range: ClosedRange<Double> {
        switch self {
        case .brightness: return -150...150
        case .contrast: return -50...100
        case .exposure: return -20...20
        case .offset: return -0.5...0.5
        case .hue: return -180...180
        case .saturation, .lightness, .vibrance: return -100...100
        case .temperature, .tint: return -100...100
        }
    }

    var step: Double {
        switch self {
        case .exposure: return 0.1
        case .offset: return 0.01
        default: return 1
        }
    }

    var decimals: Int {
        switch self {
        case .exposure: return 1
        case .offset: return 2
        default: return 0
        }
    }
}

/// The panel's second level. The head's group row carries the product's four
/// categories; 细节 and 光线矫正 have no engine path yet, so they are only
/// drawn as disabled entries there.
enum AdjCategory: String, CaseIterable {
    case light
    case color
    case detail
    case lightFix

    var title: String {
        switch self {
        case .light: return "亮度/对比度"
        case .color: return "饱和度"
        case .detail: return "细节"
        case .lightFix: return "光线矫正"
        }
    }

    /// The short name the group entry row uses.
    var shortTitle: String {
        switch self {
        case .light: return "光效"
        case .color: return "色彩"
        case .detail: return "细节"
        case .lightFix: return "光线矫正"
        }
    }

    var fields: [AdjField] {
        switch self {
        case .light: return [.brightness, .contrast, .exposure, .offset]
        case .color: return [.hue, .saturation, .lightness, .vibrance,
                             .temperature, .tint]
        case .detail, .lightFix: return []
        }
    }
}

/// One one-shot correction in 光线矫正. The desktop's Image menu has the same
/// three commands; each reads the active layer's histogram and writes levels
/// as one undoable step.
struct AdjLightFix: Identifiable {
    let id: String
    let title: String
    let symbol: String
}

let pcLightFixes: [AdjLightFix] = [
    AdjLightFix(id: "image.autoTone", title: "自动色调", symbol: "wand.and.stars"),
    AdjLightFix(id: "image.autoContrast", title: "自动对比度",
                symbol: "circle.lefthalf.filled"),
    AdjLightFix(id: "image.autoColor", title: "自动颜色", symbol: "paintpalette"),
]

/// The mobile adjustments panel. One slider shows at a time; the icon strip
/// below it switches the parameter, with 局部 as the first action in 光效.
/// 光效 is brightness, contrast, exposure and fill light; 色彩 is hue,
/// saturation, lightness, vibrance and the color balance temperature/tint
/// axes. Every slider moves through `layer.setAdjustment`, so the image stays
/// editable, and one drag shares one `coalesce` key, so it is one undo step.
/// Layer ids come from the create reply; the engine owns them.
struct AdjustPanel: View {
    var close: () -> Void
    /// Runs one command and returns the full reply (`{"ok":…,"result":…}`).
    var run: (String, String) -> String?
    var hasFastPreview: () -> Bool = { false }
    /// The host draws its own edit head (✕ / ✓) on iOS. The Android host has
    /// no edit head yet, so it keeps the panel's own header.
    var showsHeader: Bool = true
    /// Set by a host whose edit head carries the category row.
    var shownCategory: AdjCategory? = nil
    /// A selection is the edit's scope: the panel says so and every new
    /// adjustment layer is masked by it.
    var appliesToSelection: Bool = false

    @State private var values: [AdjField: Double] = [:]
    @State private var layerIDs: [String: Int] = [:]
    @State private var lightFixStatus = ""
    /// One box per sheet: the binding's setter runs before the view re-renders,
    /// so the drag key must be a reference the closure already holds — a
    /// `@State` value would still read the previous render's `nil` on the
    /// first tick and split the drag into two history steps (P-089).
    @State private var dragKey = DragKeyBox()
    @State private var status = "调整图层会建在当前图层上方"
    @State private var ownCategory: AdjCategory = .light
    /// The parameter strip shows one slider at a time, as the reference
    /// editor does, so the panel keeps one compact height for every category.
    @State private var lightField: AdjField = .brightness
    @State private var colorField: AdjField = .saturation

    private var category: AdjCategory { shownCategory ?? ownCategory }

    private var selectedField: AdjField {
        get { category == .light ? lightField : colorField }
        nonmutating set {
            if category == .light { lightField = newValue } else { colorField = newValue }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsHeader {
                HStack(spacing: 8) {
                    Text("调整")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(MobileStyle.chromeLabel)
                    Spacer(minLength: 0)
                    Button("收起") { close() }
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(MobileStyle.accent)
                }
            }
            if showsHeader {
                categoryPills
            }
            if appliesToSelection {
                SelectionScopeBadge()
            }
            if category == .lightFix {
                lightFixStrip
                if !lightFixStatus.isEmpty {
                    Text(lightFixStatus)
                        .font(.system(size: 10.5))
                        .foregroundColor(MobileStyle.chromeSecondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("adjust.lightfix.status")
                }
            } else {
                PanelSliderRow(title: selectedField.title,
                               value: binding(selectedField),
                               range: selectedField.range,
                               step: selectedField.step,
                               text: valueText(selectedField),
                               reset: { resetField(selectedField) },
                               onEditingChanged: { editingChanged($0) })
                    .accessibilityIdentifier("adjust.slider")
                parameterStrip
            }
            if showsHeader || Self.showsDragDebug {
                Text(status)
                    .font(.system(size: 10.5))
                    .foregroundColor(MobileStyle.chromeSecondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .editorPanel()
    }

    /// One-shot desktop corrections, as tiles in the same strip language.
    private var lightFixStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(pcLightFixes) { fix in
                    PanelTile(title: fix.title, symbol: fix.symbol) {
                        applyLightFix(fix)
                    }
                    .accessibilityIdentifier("adjust.lightfix.\(fix.id)")
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func applyLightFix(_ fix: AdjLightFix) {
        guard let reply = run(fix.id, "{}") else {
            lightFixStatus = "\(fix.title)失败：没有回复"
            return
        }
        if reply.contains("\"ok\":true") {
            // The canvas shows the result; a line repeating it is noise.
            lightFixStatus = ""
        } else {
            lightFixStatus = "\(fix.title)失败：" + (Self.errorText(reply) ?? "请选择有像素的图层")
        }
    }

    /// The engine's `error` field, or nil when the reply has none.
    static func errorText(_ reply: String) -> String? {
        guard let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = root["error"] as? String, !error.isEmpty else { return nil }
        return error
    }

    /// The reference editor's parameter row: icon over label, accent while
    /// selected, with 局部 as the first action in 光效.
    private var parameterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(category.fields, id: \.rawValue) { field in
                    PanelTile(title: field.title, symbol: field.symbol,
                              isSelected: field == selectedField) {
                        selectedField = field
                    }
                    .accessibilityIdentifier("adjust.field.\(field.rawValue)")
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var categoryPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(AdjCategory.allCases, id: \.rawValue) { item in
                    PanelTab(title: item.title, isSelected: item == category) {
                        ownCategory = item
                    }
                    .accessibilityIdentifier("adjust.category.\(item.rawValue)")
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func binding(_ field: AdjField) -> Binding<Double> {
        Binding(
            get: { values[field] ?? 0 },
            set: { set(field, to: $0) }
        )
    }

    private func valueText(_ field: AdjField) -> String {
        let v = values[field] ?? 0
        let shown = String(format: "%.\(field.decimals)f", v)
        return v > 0 ? "+\(shown)" : shown
    }

    private static var showsDragDebug: Bool {
        ProcessInfo.processInfo.environment["PC_DEBUG_COUNTERS"] == "1"
    }

    /// The coalesce-key counters are only for the UI test; the panel itself
    /// shows the layer, not the mechanics.
    private static func dragDebug(_ key: DragKeyBox) -> String {
        showsDragDebug
            ? " · k\(key.keysCreated) t\(key.ticks) e\(key.endsSeen) s\(key.truesSeen)"
            : ""
    }

    /// Update the control on every tick and limit how often it edits the
    /// document. The end callback flushes a value held by the throttle.
    private func set(_ field: AdjField, to value: Double) {
        let now = Date()
        // The Android end event can repeat the last tick's value.
        if values[field] == value { return }
        values[field] = value
        if dragKey.current == nil || (!dragKey.open && now.timeIntervalSince(dragKey.lastTick) > 10) {
            // A host that never reports the gesture (accessibility adjust):
            // the first tick starts the key, and only a quiet spell longer
            // than any preview render separates it from the next gesture.
            dragKey.startKey()
        }
        dragKey.lastTick = now
        dragKey.group = field.group
        dragKey.dirty = true
        dragKey.ticks += 1
        let interval = field.group == "bc" && hasFastPreview() ? 0.10 : 0.25
        if now.timeIntervalSince(dragKey.lastSend) >= interval {
            flushAdjustment()
        }
    }

    /// Applies the latest value of the group being dragged under the drag's
    /// key. `apply` reads the whole group from `values`, so one call always
    /// carries the newest settings.
    private func flushAdjustment() {
        guard dragKey.dirty, let key = dragKey.current, let group = dragKey.group else { return }
        dragKey.dirty = false
        dragKey.lastSend = Date()
        apply(group, key: key)
    }

    /// Reset only edits an existing layer, under its own key so the next drag
    /// does not coalesce with it; creating a layer just to zero it would leave
    /// an adjustment that changes nothing.
    private func resetField(_ field: AdjField) {
        guard values[field] != 0 else { return }
        values[field] = 0
        if layerIDs[field.group] != nil {
            apply(field.group, key: "adj:\(UUID().uuidString)")
        }
    }

    /// CrossSwift brackets the final binding write with two `false` calls.
    /// Flush the value and close the key after that write.
    private func editingChanged(_ editing: Bool) {
        if editing {
            dragKey.truesSeen += 1
            if !dragKey.open { dragKey.startKey() }
            dragKey.open = true
        } else {
            #if os(Android)
            if !dragKey.ending {
                dragKey.ending = true
                return
            }
            dragKey.ending = false
            #endif
            flushAdjustment()
            dragKey.open = false
            dragKey.current = nil
            dragKey.endsSeen += 1
        }
    }

    private func apply(_ group: String, key: String) {
        if let id = layerIDs[group] {
            let command = "layer.setAdjustment"
            if let reply = run(command, setParams(group, layer: id, key: key)),
               !reply.contains("\"ok\":true") {
                status = String(reply.prefix(120))
            } else {
                status = "\(groupTitle(group)) · 图层 \(id)" + Self.dragDebug(dragKey)
            }
            return
        }
        let create = "layer.newAdjustmentLayer.\(createKind(group))"
        guard let reply = run(create, createParams(group, key: key)),
              let id = Self.layerID(from: reply) else {
            status = "无法创建调整图层"
            return
        }
        layerIDs[group] = id
        status = "\(groupTitle(group)) · 图层 \(id)"
    }

    private func createKind(_ group: String) -> String {
        switch group {
        case "bc": return "brightnessContrast"
        case "exposure": return "exposure"
        case "hsl": return "hueSaturation"
        case "vib": return "vibrance"
        default: return "colorBalance"
        }
    }

    private func groupTitle(_ group: String) -> String {
        switch group {
        case "bc": return "亮度/对比度"
        case "exposure": return "曝光"
        case "hsl": return "色相/饱和度"
        case "vib": return "鲜艳度"
        default: return "色温/色调"
        }
    }

    /// The group's settings plus the new-layer options the create command takes.
    private func createParams(_ group: String, key: String) -> String {
        var keys = groupParams(group, key: key)
        keys["name"] = "\"\(groupTitle(group))\""
        keys["coalesce"] = "\"\(key)\""
        // The selection is the session's scope: it masks this layer and stays
        // for the next one until the user clears it.
        keys["keepSelection"] = "true"
        return Self.object(keys)
    }

    /// The group's settings plus the layer the set command edits.
    private func setParams(_ group: String, layer: Int, key: String) -> String {
        var keys = groupParams(group, key: key)
        keys["layer"] = "\(layer)"
        keys["coalesce"] = "\"\(key)\""
        return Self.object(keys)
    }

    private func groupParams(_ group: String, key: String) -> [String: String] {
        let b = values[.brightness] ?? 0
        let c = values[.contrast] ?? 0
        let e = values[.exposure] ?? 0
        let o = values[.offset] ?? 0
        let h = values[.hue] ?? 0
        let s = values[.saturation] ?? 0
        let l = values[.lightness] ?? 0
        let v = values[.vibrance] ?? 0
        let t = values[.temperature] ?? 0
        let tint = values[.tint] ?? 0
        switch group {
        case "bc":
            return ["brightness": "\(b)", "contrast": "\(c)"]
        case "exposure":
            return ["exposure": "\(e)", "offset": "\(o)"]
        case "hsl":
            return ["hue": "\(h)", "saturation": "\(s)", "lightness": "\(l)"]
        case "vib":
            return ["vibrance": "\(v)"]
        default:
            // Color Balance's midtone triplet is cyan–red, magenta–green,
            // yellow–blue: 色调 is the magenta axis and a warmer temperature is
            // a negative yellow–blue value.
            return ["midtones": "[0,\(tint),\(-t)]", "preserveLuminosity": "true"]
        }
    }

    private static func object(_ fields: [String: String]) -> String {
        "{" + fields.map { "\(pcJsonString($0.key)):\($0.value)" }.joined(separator: ",") + "}"
    }

    /// The `layer` field of a create reply: `{"ok":true,"result":{"layer":9}}`.
    static func layerID(from reply: String) -> Int? {
        guard let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = root["result"] as? [String: Any],
              let id = result["layer"] as? Int else { return nil }
        return id
    }
}

/// Holds the coalesce key of the drag in progress. A class so every binding
/// setter, including the first tick of a drag, sees the key the gesture
/// callback just wrote.
final class DragKeyBox {
    var current: String?
    var group: String?
    var lastTick = Date.distantPast
    var lastSend = Date.distantPast
    var ending = false
    /// True between `onEditingChanged(true)` and `(false)`. A host that never
    /// reports the callbacks leaves it false and relies on the quiet spell.
    var open = false
    var dirty = false
    var keysCreated = 0
    var ticks = 0
    var endsSeen = 0
    var truesSeen = 0

    func startKey() {
        current = "adj:\(UUID().uuidString)"
        lastTick = Date()
        lastSend = .distantPast
        keysCreated += 1
    }
}
