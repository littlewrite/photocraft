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
        VStack(spacing: 12) {
            HStack {
                Text("Batch processing").font(.headline)
                Spacer()
                Button("Done", action: close).frame(minWidth: 48, minHeight: 48).disabled(batch.running || batch.importing)
            }
            Button(action: pick) {
                Text(batch.importing ? "Importing photos…" : "Select photos")
                    .frame(maxWidth: .infinity, minHeight: 48)
            }.buttonStyle(.plain)
                .background(Color.secondary.opacity(0.12)).cornerRadius(10)
                .disabled(batch.running || batch.importing)
            Text("Apply the same new adjustments to each photo. Size keeps the original aspect ratio. Originals are preserved.")
                .font(.caption).foregroundColor(.secondary)
            if !batch.sources.isEmpty {
                HStack {
                    Text("Selected: \(batch.selected.count) / \(batch.sources.count)")
                    Spacer()
                    Button("Select all") { batch.selected = Set(batch.sources) }
                        .disabled(batch.running)
                }.font(.footnote)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(batch.sources, id: \.self) { path in
                        Button {
                            batch.toggle(path)
                        } label: {
                            HStack {
                                Text(batch.selected.contains(path) ? "✓" : "○")
                                Text(URL(fileURLWithPath: path).lastPathComponent).lineLimit(1)
                                Spacer()
                            }.frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(batch.running)
                        .accessibilityIdentifier("batch.source." + URL(fileURLWithPath: path).lastPathComponent)
                    }
                    parameters
                    results
                }
            }
            if !batch.error.isEmpty { Text(batch.error).font(.caption).foregroundColor(.red) }
            if batch.running {
                Text("Processed: \(batch.snapshot?.completed ?? 0) / \(batch.snapshot?.total ?? 0)")
                Button(batch.snapshot?.cancelRequested == true ? "Finishing current photo…" : "Cancel after current photo") { batch.cancel() }
                    .disabled(batch.snapshot?.cancelRequested == true)
            } else if !batch.selected.isEmpty {
                Button { batch.start(output: output) } label: {
                    Text("Apply and create copies").frame(maxWidth: .infinity, minHeight: 48)
                }.buttonStyle(.plain)
                    .background(Color.secondary.opacity(0.18)).cornerRadius(10)
                    .disabled(batch.importing)
            }
        }.padding(16)
    }

    private var parameters: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Exposure: \(String(format: "%.1f", batch.adjustments.exposure)) EV")
            Slider(value: $batch.adjustments.exposure, in: -5...5, step: 0.1)
                .accessibilityLabel("Exposure")
            Text("Hue: \(Int(batch.adjustments.hue))°")
            Slider(value: $batch.adjustments.hue, in: -180...180, step: 1)
                .accessibilityLabel("Hue")
            Text("Saturation: \(Int(batch.adjustments.saturation))")
            Slider(value: $batch.adjustments.saturation, in: -100...100, step: 1)
                .accessibilityLabel("Saturation")
            Text("Size: \(Int(batch.adjustments.sizePercent))% · keep aspect ratio")
            Slider(value: $batch.adjustments.sizePercent, in: 1...100, step: 1)
                .accessibilityLabel("Size percentage")
            Text("White balance and local operations are not connected yet.")
                .font(.caption).foregroundColor(.secondary)
        }.disabled(batch.running)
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
                                Text("Open processed copy").frame(minHeight: 48)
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
    case "running": return "Processing"
    case "done": return "Completed"
    case "completedWithErrors": return "Completed with errors"
    case "cancelled": return "Cancelled"
    case "failed": return "Failed"
    case "pending": return "Waiting"
    case "succeeded": return "Created copy"
    default: return state
    }
}
