import SwiftUI
import SteelSeriesKit

/// The bytes that would have gone to the mouse.
struct LogView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(model.transport.isDryRun ? "Output reports (dry run: not sent)" : "Output reports (live)")
                    .font(.headline)
                Spacer()
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.log.map(line).joined(separator: "\n"), forType: .string)
                }
                .disabled(model.log.isEmpty)
                Button("Clear") { model.clearLog() }
                    .disabled(model.log.isEmpty)
            }
            .padding(8)
            Divider()
            ScrollViewReader { proxy in
                List(model.log) { entry in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(entry.date.formatted(date: .omitted, time: .standard)) · \(entry.device) · \(entry.label)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(entry.report.hexString)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                    }
                    .id(entry.id)
                }
                .overlay {
                    if model.log.isEmpty {
                        Text("Press Apply or Save to Mouse to see the bytes.")
                            .foregroundStyle(.secondary)
                    }
                }
                .onChange(of: model.log.last?.id) { _, id in
                    if let id { proxy.scrollTo(id, anchor: .bottom) }
                }
            }
        }
    }

    private func line(_ entry: TransportLogEntry) -> String {
        "\(entry.label): \(entry.report.hexString)"
    }
}
