import SwiftUI

/// One row of the History panel. `index` is the engine's state index, oldest
/// first; `history.selectState` takes it back there in one step.
struct HistoryRow: Identifiable, Equatable {
    var index: Int
    var label: String
    var isCurrent: Bool
    var isFuture: Bool
    var id: Int { index }
}

struct HistorySnapshot: Equatable {
    var rows: [HistoryRow]

    var current: Int { rows.first(where: \.isCurrent)?.index ?? 0 }

    init?(reply: String) {
        guard let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["ok"] as? Bool == true,
              let result = root["result"] as? [String: Any],
              let labels = result["labels"] as? [String],
              let current = result["current"] as? Int else { return nil }
        rows = labels.enumerated().map { index, label in
            HistoryRow(index: index, label: label.isEmpty ? "未命名操作" : label,
                       isCurrent: index == current, isFuture: index > current)
        }
    }
}

/// The editor's History list: past steps stay selectable, the current step is
/// marked, and the undoable steps after it are shown as future steps.
struct HistoryPanel: View {
    var rows: [HistoryRow]
    var undo: () -> Void
    var redo: () -> Void
    var select: (Int) -> Void
    var close: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var current: Int { rows.first(where: \.isCurrent)?.index ?? 0 }

    var body: some View {
        VStack(spacing: 0) {
            header
            banner
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        Button { select(row.index) } label: { rowLabel(row) }
                            .buttonStyle(.plain)
                            .disabled(row.isCurrent)
                            .accessibilityIdentifier("history.row.\(row.index)")
                    }
                }.padding(.vertical, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MobileStyle.chrome)
    }

    private var header: some View {
        HStack(spacing: 2) {
            icon("chevron.left", label: "返回编辑器", id: "history.close", action: close)
            VStack(alignment: .leading, spacing: 2) {
                Text("历史").font(.headline).lineLimit(1)
                if !rows.isEmpty {
                    Text("\(current + 1) / \(rows.count)").font(.caption2)
                        .foregroundColor(MobileStyle.chromeSecondary).monospacedDigit()
                        .accessibilityIdentifier("history.position")
                }
            }
            Spacer(minLength: 0)
            icon("arrow.uturn.backward", label: "撤销", id: "history.undo", action: undo)
            icon("arrow.uturn.forward", label: "重做", id: "history.redo", action: redo)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundColor(MobileStyle.chromeLabel)
        .background(MobileStyle.chrome)
    }

    private var banner: some View {
        HStack(spacing: 8) {
            Image(systemName: "clock.arrow.circlepath").font(.caption)
            Text("点任意步骤跳转；未做新操作时，后面的步骤仍可前进。")
                .font(.caption).lineLimit(2)
            Spacer(minLength: 0)
        }
        .foregroundColor(MobileStyle.chromeSecondary)
        .padding(.horizontal, MobileStyle.pageInset)
        .padding(.vertical, 10)
        .background(colorScheme == .dark ? Color(white: 0.12) : MobileStyle.chrome)
    }

    private func rowLabel(_ row: HistoryRow) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(row.isCurrent ? MobileStyle.accent
                      : MobileStyle.chromeSecondary.opacity(row.isFuture ? 0.35 : 0.7))
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 3) {
                Text(row.label).font(.subheadline).lineLimit(1)
                    .foregroundColor(row.isFuture ? MobileStyle.chromeSecondary
                                     : MobileStyle.chromeLabel)
                if row.isFuture {
                    Text("可前进").font(.caption2).foregroundColor(MobileStyle.chromeSecondary)
                }
            }
            Spacer(minLength: 0)
            if row.isCurrent {
                Text("当前").font(.caption2).foregroundColor(MobileStyle.accent)
            }
        }
        .padding(.horizontal, MobileStyle.pageInset)
        .frame(minHeight: MobileStyle.touchTarget)
        .background(row.isCurrent ? MobileStyle.accentSoft : Color.clear)
        .contentShape(Rectangle())
    }

    private func icon(_ symbol: String, label: String, id: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body).frame(width: 44, height: 48)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}
