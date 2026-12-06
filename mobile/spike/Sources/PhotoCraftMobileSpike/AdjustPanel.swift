import SwiftUI

/// One row of the adjustments sheet. Each field belongs to an engine
/// adjustment layer group; a group's layer is created the first time one of
/// its sliders moves, so opening the sheet leaves no history behind.
enum AdjField: String, CaseIterable {
    case brightness
    case contrast
    case exposure
    case saturation
    case temperature

    var group: String {
        switch self {
        case .brightness, .contrast: return "bc"
        case .exposure: return "exposure"
        case .saturation: return "sat"
        case .temperature: return "wb"
        }
    }

    var title: String {
        switch self {
        case .brightness: return "亮度"
        case .contrast: return "对比度"
        case .exposure: return "曝光"
        case .saturation: return "饱和度"
        case .temperature: return "色温"
        }
    }

    var range: ClosedRange<Double> {
        switch self {
        case .brightness: return -150...150
        case .contrast: return -50...100
        case .exposure: return -20...20
        case .saturation: return -100...100
        case .temperature: return -100...100
        }
    }

    var step: Double { self == .exposure ? 0.1 : 1 }

    var decimals: Int { self == .exposure ? 1 : 0 }
}

/// The mobile adjustments sheet: brightness/contrast, exposure, saturation and
/// temperature (color balance's yellow–blue axis) on adjustment layers above
/// the active layer. Every slider moves through `layer.setAdjustment`, so the
/// image stays editable, and one drag shares one `coalesce` key, so it is one
/// undo step. Layer ids come from the create reply; the engine owns them.
struct AdjustPanel: View {
    var close: () -> Void
    /// Runs one command and returns the full reply (`{"ok":…,"result":…}`).
    var run: (String, String) -> String?

    @State private var values: [AdjField: Double] = [:]
    @State private var layerIDs: [String: Int] = [:]
    /// One box per sheet: the binding's setter runs before the view re-renders,
    /// so the drag key must be a reference the closure already holds — a
    /// `@State` value would still read the previous render's `nil` on the
    /// first tick and split the drag into two history steps (P-089).
    @State private var dragKey = DragKeyBox()
    @State private var status = "调整图层会建在当前图层上方"

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text("调整").font(.headline)
                Text("adjustment layers").font(.caption).foregroundColor(.secondary)
                Spacer()
                Button("完成") { close() }
            }
            .padding(.horizontal, 4)

            ScrollView {
                VStack(spacing: 10) {
                    groupCard(title: "亮度 / 对比度", fields: [.brightness, .contrast])
                    groupCard(title: "曝光", fields: [.exposure])
                    groupCard(title: "饱和度", fields: [.saturation])
                    groupCard(title: "色温", fields: [.temperature])
                }
                .padding(.vertical, 4)
            }

            Text(status)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
        }
        .padding(12)
    }

    private func groupCard(title: String, fields: [AdjField]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if fields.count > 1 {
                Text(title).font(.caption).foregroundColor(.secondary)
            }
            ForEach(fields, id: \.rawValue) { field in
                row(field)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
    }

    private func row(_ field: AdjField) -> some View {
        HStack(spacing: 8) {
            Text(field.title)
                .font(.footnote)
                .frame(width: 52, alignment: .leading)
            // The drag owns the key: `onEditingChanged(true)` starts it and
            // `false` ends it. CrossSwift sends `true` before every tick, so
            // the handler only creates a key when none exists; that keeps one
            // gesture in one history step however slow the ticks are (P-089,
            // P-099). The tick clock in `set` is the fallback for a slider
            // that never reports an end.
            Slider(value: binding(field), in: field.range, step: field.step) { editing in
                editingChanged(editing)
            }
            Text(valueText(field))
                .font(.footnote.monospacedDigit())
                .foregroundColor(.secondary)
                .frame(width: 44, alignment: .trailing)
            Button {
                reset(field)
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .foregroundColor(.secondary)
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

    /// The coalesce-key counters are only for the UI test; the sheet itself
    /// shows the layer, not the mechanics.
    private static func dragDebug(_ key: DragKeyBox) -> String {
        ProcessInfo.processInfo.environment["PC_DEBUG_COUNTERS"] == "1"
            ? " · k\(key.keysCreated) t\(key.ticks) e\(key.endsSeen) s\(key.truesSeen)"
            : ""
    }

    /// A slider tick. The UI value updates on every tick, but the engine is
    /// called at most four times a second: on a 24 MP document one preview
    /// render can block longer than a second, and a command per tick queues
    /// the rest of the gesture behind it (P-099). The drag key is created once
    /// and closed by `editingChanged(false)`, which also flushes the last
    /// value; a block inside the gesture must never rotate the key.
    private func set(_ field: AdjField, to value: Double) {
        let now = Date()
        // A repeated value — the final tick Compose sends after `onDragEnd` is
        // the same value again — needs no command and must not touch the key.
        if values[field] == value { return }
        values[field] = value
        if dragKey.current == nil || now.timeIntervalSince(dragKey.lastTick) > 10 {
            // A host that never reports the gesture (accessibility adjust):
            // the first tick starts the key, and only a quiet spell longer
            // than any preview render separates it from the next gesture.
            dragKey.startKey()
        }
        dragKey.lastTick = now
        dragKey.group = field.group
        dragKey.dirty = true
        dragKey.ticks += 1
        if now.timeIntervalSince(dragKey.lastSend) >= 0.25 {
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

    /// One key per gesture. CrossSwift sends `true` before every tick and
    /// native SwiftUI once at the start; only the first `true` of a gesture
    /// starts a key, and `false` closes it. The key survives a short grace
    /// window because Compose can deliver one last drag tick after
    /// `onDragEnd` (P-089, P-099).
    private func editingChanged(_ editing: Bool) {
        let now = Date()
        if editing {
            dragKey.truesSeen += 1
            if dragKey.open {
                if now.timeIntervalSince(dragKey.lastTick) > 10 { dragKey.startKey() }
                return
            }
            dragKey.open = true
            if dragKey.current == nil || now.timeIntervalSince(dragKey.closedAt) > 1.5 {
                dragKey.startKey()
            }
        } else {
            flushAdjustment()
            dragKey.open = false
            dragKey.closedAt = now
            dragKey.endsSeen += 1
        }
    }

    private func reset(_ field: AdjField) {
        guard values[field] != 0 else { return }
        values[field] = 0
        // Reset only edits an existing layer; creating one to set it to its
        // defaults would leave an adjustment that changes nothing.
        if layerIDs[field.group] != nil {
            apply(field.group, key: "adj:\(UUID().uuidString)")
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
        case "sat": return "hueSaturation"
        default: return "colorBalance"
        }
    }

    private func groupTitle(_ group: String) -> String {
        switch group {
        case "bc": return "亮度/对比度"
        case "exposure": return "曝光"
        case "sat": return "饱和度"
        default: return "色温"
        }
    }

    /// The group's settings plus the new-layer options the create command takes.
    private func createParams(_ group: String, key: String) -> String {
        var keys = groupParams(group, key: key)
        keys["name"] = "\"\(groupTitle(group))\""
        keys["coalesce"] = "\"\(key)\""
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
        let s = values[.saturation] ?? 0
        let t = values[.temperature] ?? 0
        switch group {
        case "bc":
            return ["brightness": "\(b)", "contrast": "\(c)"]
        case "exposure":
            return ["exposure": "\(e)"]
        case "sat":
            return ["saturation": "\(s)"]
        default:
            // Color Balance's third slider runs yellow (−) to blue (+), so a
            // warmer temperature is a negative yellow–blue value.
            return ["midtones": "[0,0,\(-t)]", "preserveLuminosity": "true"]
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
    var closedAt = Date.distantPast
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
        keysCreated += 1
    }
}
