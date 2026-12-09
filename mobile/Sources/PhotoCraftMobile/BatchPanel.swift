import Foundation
import SwiftUI

@_silgen_name("pc_engine_execute")
private func batchExecute(_ command: UnsafePointer<CChar>, _ params: UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>?
@_silgen_name("pc_engine_string_free")
private func batchFree(_ text: UnsafeMutablePointer<CChar>?)

@MainActor
final class BatchController: ObservableObject {
    @Published var sources: [String] = []
    @Published var selected: Set<String> = []
    @Published var adjustments = BatchAdjustments()
    @Published var snapshot: BatchSnapshot?
    @Published var error = ""
    @Published var importing = false
    var outputRoot: String?
    var running: Bool { snapshot?.running == true }

    func receive(_ paths: [String], error: String = "") {
        importing = false
        self.error = error
        guard !running else { return }
        if let previous = snapshot {
            _ = reply("batch.release", "{\"id\":\(previous.id)}")
            snapshot = nil
        }
        var seen = Set<String>()
        sources = paths.filter { seen.insert($0).inserted }
        selected = Set(sources)
    }

    func toggle(_ path: String) {
        if selected.contains(path) { selected.remove(path) }
        else { selected.insert(path) }
    }

    func start(output: String) {
        guard !running, !importing else { return }
        do {
            let params = try adjustments.request(sources: sources, selected: selected, output: output)
            if let previous = snapshot {
                guard reply("batch.release", "{\"id\":\(previous.id)}") != nil else { return }
                snapshot = nil
            }
            guard let data = reply("batch.start", params) else { return }
            snapshot = try JSONDecoder().decode(BatchSnapshot.self, from: data)
            error = ""
            poll()
        } catch { self.error = error.localizedDescription }
    }

    func cancel() {
        guard let snapshot, snapshot.running else { return }
        if let data = reply("batch.cancel", "{\"id\":\(snapshot.id)}") {
            self.snapshot = try? JSONDecoder().decode(BatchSnapshot.self, from: data)
        }
    }

    private func poll() {
        guard let current = snapshot, current.running else { return }
        guard let data = reply("batch.state", "{\"id\":\(current.id)}") else { return }
        do { snapshot = try JSONDecoder().decode(BatchSnapshot.self, from: data) }
        catch { self.error = error.localizedDescription; return }
        if snapshot?.running == true {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.poll() }
        }
    }

    private func reply(_ command: String, _ params: String) -> Data? {
        guard let pointer = command.withCString({ command in
            params.withCString { batchExecute(command, $0) }
        }) else { error = "The batch engine did not respond."; return nil }
        defer { batchFree(pointer) }
        let data = Data(String(cString: pointer).utf8)
        do {
            guard let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  envelope["ok"] as? Bool == true, let result = envelope["result"] else {
                let envelope = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                error = envelope?["error"] as? String ?? "Batch processing failed."
                return nil
            }
            return try JSONSerialization.data(withJSONObject: result)
        } catch { self.error = error.localizedDescription; return nil }
    }
}

/// Shared phone/tablet list and parameter surface. The host supplies scoped
/// photo imports and the action that opens a processed copy in the editor.
struct BatchPanel: View {
    @ObservedObject var batch: BatchController
    var output: String
    var pick: () -> Void
    var open: (String) -> Void
    var close: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("批量处理")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(MobileStyle.ink)
                    Text("对每张照片应用相同的调整")
                        .font(.system(size: 11.5))
                        .foregroundColor(MobileStyle.muted)
                }
                Spacer(minLength: 0)
                Button("完成", action: close)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(MobileStyle.accent)
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .buttonStyle(.plain)
                    .disabled(batch.running || batch.importing)
            }
            Button(action: pick) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7)
                            .fill(MobileStyle.accent)
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 34, height: 34)
                    Text(batch.importing ? "正在导入照片…" : "选择照片")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(MobileStyle.ink)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(MobileStyle.card)
                .overlay(
                    RoundedRectangle(cornerRadius: MobileStyle.cornerRadius)
                        .stroke(MobileStyle.hairline, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: MobileStyle.cornerRadius))
            }.buttonStyle(.plain)
                .disabled(batch.running || batch.importing)
            Text("尺寸保持原始比例，原片不会被改动。")
                .font(.system(size: 11))
                .foregroundColor(MobileStyle.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !batch.sources.isEmpty {
                HStack {
                    Text("已选 \(batch.selected.count) / \(batch.sources.count)")
                        .font(.system(size: 12))
                        .foregroundColor(MobileStyle.ink)
                        .monospacedDigit()
                    Spacer()
                    Button("全选") { batch.selected = Set(batch.sources) }
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(MobileStyle.accent)
                        .buttonStyle(.plain)
                        .disabled(batch.running)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(batch.sources, id: \.self) { path in
                        Button {
                            batch.toggle(path)
                        } label: {
                            HStack(spacing: 9) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(batch.selected.contains(path) ? MobileStyle.accent : Color.clear)
                                    RoundedRectangle(cornerRadius: 4)
                                        .stroke(batch.selected.contains(path) ? Color.clear : MobileStyle.hairline, lineWidth: 1)
                                    if batch.selected.contains(path) {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(.white)
                                    }
                                }
                                .frame(width: 18, height: 18)
                                Text(URL(fileURLWithPath: path).lastPathComponent)
                                    .font(.system(size: 12.5))
                                    .foregroundColor(MobileStyle.ink)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10)
                            .frame(minHeight: 44)
                            .background(MobileStyle.card)
                            .overlay(
                                RoundedRectangle(cornerRadius: MobileStyle.controlRadius)
                                    .stroke(MobileStyle.hairline, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: MobileStyle.controlRadius))
                        }
                        .buttonStyle(.plain)
                        .disabled(batch.running)
                        .accessibilityIdentifier("batch.source." + URL(fileURLWithPath: path).lastPathComponent)
                    }
                    parameters
                    results
                }
            }
            if !batch.error.isEmpty {
                Text(batch.error).font(.system(size: 11)).foregroundColor(.red)
            }
            if batch.running {
                Text("已处理 \(batch.snapshot?.completed ?? 0) / \(batch.snapshot?.total ?? 0)")
                    .font(.system(size: 11))
                    .foregroundColor(MobileStyle.muted)
                    .monospacedDigit()
                Button(batch.snapshot?.cancelRequested == true ? "正在完成当前照片…" : "完成当前照片后取消") { batch.cancel() }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(MobileStyle.accent)
                    .buttonStyle(.plain)
                    .disabled(batch.snapshot?.cancelRequested == true)
            } else if !batch.selected.isEmpty {
                Button { batch.start(output: output) } label: {
                    Text("应用并生成副本")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(MobileStyle.accent)
                        .clipShape(RoundedRectangle(cornerRadius: MobileStyle.controlRadius))
                }.buttonStyle(.plain)
                    .disabled(batch.importing)
            }
        }
        .padding(MobileStyle.pageInset)
        .background(MobileStyle.warm)
    }

    private var parameters: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("参数")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(MobileStyle.ink)
            Text("曝光：\(String(format: "%.1f", batch.adjustments.exposure)) EV")
                .font(.system(size: 11))
                .foregroundColor(MobileStyle.muted)
                .monospacedDigit()
            Slider(value: $batch.adjustments.exposure, in: -5...5, step: 0.1)
                .tint(MobileStyle.accent)
                .accessibilityLabel("曝光")
            Text("色相：\(Int(batch.adjustments.hue))°")
                .font(.system(size: 11))
                .foregroundColor(MobileStyle.muted)
                .monospacedDigit()
            Slider(value: $batch.adjustments.hue, in: -180...180, step: 1)
                .tint(MobileStyle.accent)
                .accessibilityLabel("色相")
            Text("饱和度：\(Int(batch.adjustments.saturation))")
                .font(.system(size: 11))
                .foregroundColor(MobileStyle.muted)
                .monospacedDigit()
            Slider(value: $batch.adjustments.saturation, in: -100...100, step: 1)
                .tint(MobileStyle.accent)
                .accessibilityLabel("饱和度")
            Text("尺寸：\(Int(batch.adjustments.sizePercent))% · 保持比例")
                .font(.system(size: 11))
                .foregroundColor(MobileStyle.muted)
                .monospacedDigit()
            Slider(value: $batch.adjustments.sizePercent, in: 1...100, step: 1)
                .tint(MobileStyle.accent)
                .accessibilityLabel("尺寸百分比")
            Text("白平衡和局部操作尚未接通。")
                .font(.system(size: 10.5))
                .foregroundColor(MobileStyle.muted)
        }
        .padding(10)
        .background(MobileStyle.card)
        .overlay(
            RoundedRectangle(cornerRadius: MobileStyle.cornerRadius)
                .stroke(MobileStyle.hairline, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: MobileStyle.cornerRadius))
        .disabled(batch.running)
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let snapshot = batch.snapshot {
                Text(batchStateLabel(snapshot.state)).font(.headline)
                    .accessibilityIdentifier("batch.status")
                if let error = snapshot.error { Text(error).font(.caption).foregroundColor(.red) }
                ForEach(snapshot.items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(URL(fileURLWithPath: item.source).lastPathComponent) · \(batchStateLabel(item.state))").font(.caption)
                        if let error = item.error { Text(error).font(.caption).foregroundColor(.red) }
                        ForEach(item.files, id: \.self) { file in
                            Button { open(file) } label: {
                                Text("打开处理后的副本").frame(minHeight: 48)
                            }.buttonStyle(.plain).disabled(batch.running)
                        }
                    }
                }
            }
        }
    }
}

private func batchStateLabel(_ state: String) -> String {
    switch state {
    case "running": return "处理中"
    case "done": return "已完成"
    case "completedWithErrors": return "部分失败"
    case "cancelled": return "已取消"
    case "failed": return "失败"
    case "pending": return "等待"
    case "succeeded": return "已生成副本"
    default: return state
    }
}
