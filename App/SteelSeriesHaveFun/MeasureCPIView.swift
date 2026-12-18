import SwiftUI
import SteelSeriesKit

/// Read-only CPI meter: slide the mouse a known distance along a ruler and read the counts.
struct MeasureCPIView: View {
    let device: MouseDevice
    @Environment(\.dismiss) private var dismiss

    @State private var counter: MotionCounter?
    @State private var dx = 0
    @State private var dy = 0
    @State private var millimetres = 25.4
    @State private var error: String?

    private let distances: [(String, Double)] = [
        ("1 inch", 25.4), ("2 inches", 50.8), ("4 inches", 101.6),
        ("25 mm", 25), ("50 mm", 50), ("100 mm", 100),
    ]

    private var counts: Double { (Double(dx * dx) + Double(dy * dy)).squareRoot() }
    private var cpi: Double { measuredCPI(counts: counts, millimetres: millimetres) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Measure CPI").font(.title2.bold())

            Text("Line the mouse up with the start of a ruler and press Reset. Slide it straight along the ruler for exactly the distance below, then read the CPI. Press the mouse's CPI button and repeat for each stage. This only reads the mouse; nothing is sent to it.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Picker("Distance", selection: $millimetres) {
                ForEach(distances, id: \.1) { Text($0.0).tag($0.1) }
            }
            .frame(maxWidth: 260)

            HStack(alignment: .firstTextBaseline, spacing: 24) {
                VStack(alignment: .leading) {
                    Text("Measured").font(.caption).foregroundStyle(.secondary)
                    Text(counts == 0 ? "–" : "\(Int(cpi.rounded())) CPI")
                        .font(.system(size: 40, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Counts: \(Int(counts.rounded()))")
                    Text("X \(dx)   Y \(dy)").foregroundStyle(.secondary)
                }
                .font(.callout.monospacedDigit())
            }

            if let error {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Open Input Monitoring Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    Button("Try Again", action: start)
                }
                Text("After allowing access, you may need to quit and reopen the app.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            HStack {
                Button("Reset") { counter?.reset() }
                    .keyboardShortcut("r", modifiers: [])
                    .disabled(counter == nil)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
        .onAppear(perform: start)
        .onDisappear { counter?.stop() }
    }

    private func start() {
        error = nil
        counter?.stop()
        counter = nil
        if !MotionCounter.hasPermission { MotionCounter.requestPermission() }
        let counter = MotionCounter(device: device)
        counter.onUpdate = { x, y in dx = x; dy = y }
        do {
            try counter.start()
            self.counter = counter
        } catch {
            self.error = error.description
        }
    }
}
