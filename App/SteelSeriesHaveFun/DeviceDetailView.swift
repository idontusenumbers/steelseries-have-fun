import SwiftUI
import SteelSeriesKit

struct DeviceDetailView: View {
    @Environment(AppModel.self) private var model
    let device: MouseDevice
    @State private var measuring = false

    private var settings: Binding<MouseSettings> {
        Binding(
            get: { model.settings[device.id] ?? .defaults(for: device.model) },
            set: { model.settings[device.id] = $0 }
        )
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Model", value: device.model.displayName)
                LabeledContent("Product ID", value: String(format: "0x%04X", device.productID))
                LabeledContent("Firmware", value: device.firmwareDescription)
                LabeledContent("USB location", value: device.locationDescription)
            }

            if let cpi = device.model.cpi {
                CPISection(settings: settings, capability: cpi)
            }

            if let polling = device.model.pollingRate {
                Section("Polling Rate") {
                    Picker("Polling rate", selection: settings.pollingRateHz) {
                        ForEach(polling.supportedRates, id: \.self) { Text("\($0) Hz").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }

            if let lighting = device.model.lighting {
                LightingSection(settings: settings, capability: lighting)
            }

            if let error = model.lastError {
                Section { Label(error, systemImage: "xmark.octagon").foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(device.displayName)
        .toolbar {
            ToolbarItemGroup {
                Button("Measure CPI", systemImage: "ruler") { measuring = true }
                    .help("Measure the mouse's real CPI with a ruler (read-only)")
                Button("Reset to Defaults") { model.resetToDefaults(device) }
                Button("Apply") { Task { await model.apply(device) } }
                    .help("Send these settings to the mouse (dry run)")
                Button("Save to Mouse") { Task { await model.saveToMouse(device) } }
                    .help("Store the applied settings in the mouse's onboard memory (dry run)")
            }
        }
        .disabled(model.isBusy)
        .sheet(isPresented: $measuring) { MeasureCPIView(device: device) }
    }
}

private struct CPISection: View {
    @Binding var settings: MouseSettings
    let capability: CPICapability

    var body: some View {
        Section {
            ForEach(settings.cpiStages.indices, id: \.self) { index in
                HStack {
                    Button {
                        settings.activeStage = index
                    } label: {
                        Image(systemName: settings.activeStage == index ? "largecircle.fill.circle" : "circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Make this the active stage")

                    Text("Stage \(index + 1)").frame(width: 60, alignment: .leading)

                    Slider(value: cpiBinding(index),
                           in: Double(capability.table.minimum)...Double(capability.table.maximum),
                           step: Double(capability.table.step))
                        .labelsHidden()

                    TextField("CPI", value: intBinding(index), format: .number)
                        .labelsHidden()
                        .frame(width: 64)
                        .multilineTextAlignment(.trailing)
                    Text("CPI").foregroundStyle(.secondary)

                    Button {
                        removeStage(index)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .disabled(settings.cpiStages.count <= 1)
                    .help("Remove stage")
                }
            }
            Button("Add Stage", systemImage: "plus") {
                settings.cpiStages.append(settings.cpiStages.last ?? 800)
            }
            .disabled(settings.cpiStages.count >= capability.maxStages)
        } header: {
            Text("Sensitivity (CPI)")
        } footer: {
            Text("\(capability.table.minimum)–\(capability.table.maximum) CPI in steps of \(capability.table.step), up to \(capability.maxStages) stages. The filled circle marks the active stage; the mouse's CPI button cycles through them.")
                .foregroundStyle(.secondary)
        }
    }

    private func cpiBinding(_ index: Int) -> Binding<Double> {
        Binding(
            get: { Double(settings.cpiStages[index]) },
            set: { settings.cpiStages[index] = capability.table.nearestCPI(to: Int($0)) }
        )
    }

    private func intBinding(_ index: Int) -> Binding<Int> {
        Binding(
            get: { settings.cpiStages[index] },
            set: { settings.cpiStages[index] = capability.table.nearestCPI(to: $0) }
        )
    }

    private func removeStage(_ index: Int) {
        settings.cpiStages.remove(at: index)
        if settings.activeStage >= settings.cpiStages.count {
            settings.activeStage = settings.cpiStages.count - 1
        } else if settings.activeStage > index {
            settings.activeStage -= 1
        }
    }
}

private struct LightingSection: View {
    @Binding var settings: MouseSettings
    let capability: LightingCapability

    var body: some View {
        Section("Lighting") {
            Picker("Effect", selection: $settings.effect) {
                ForEach(capability.effects) { Text($0.name).tag($0.key) }
            }

            ForEach(capability.leds) { led in
                ColorPicker(led.name, selection: colorBinding(led.address), supportsOpacity: false)
            }

            HStack {
                Text("Brightness")
                Slider(value: brightnessBinding,
                       in: Double(capability.brightnessRange.lowerBound)...Double(capability.brightnessRange.upperBound),
                       step: 1)
                Text("\(settings.brightness)%").monospacedDigit().frame(width: 44, alignment: .trailing)
            }

            Button("Turn All Off") {
                for led in capability.leds { settings.ledColors[led.address] = .off }
                settings.effect = "steady"
            }
        }
    }

    private var brightnessBinding: Binding<Double> {
        Binding(get: { Double(settings.brightness) }, set: { settings.brightness = UInt8($0) })
    }

    private func colorBinding(_ address: UInt8) -> Binding<Color> {
        Binding(
            get: { Color(rgb: settings.ledColors[address] ?? .off) },
            set: { settings.ledColors[address] = LEDColor(color: $0) }
        )
    }
}

extension Color {
    init(rgb: LEDColor) {
        self.init(.sRGB, red: Double(rgb.red) / 255, green: Double(rgb.green) / 255, blue: Double(rgb.blue) / 255)
    }
}

extension LEDColor {
    init(color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        func byte(_ v: CGFloat) -> UInt8 { UInt8((min(max(v, 0), 1) * 255).rounded()) }
        self.init(red: byte(ns.redComponent), green: byte(ns.greenComponent), blue: byte(ns.blueComponent))
    }
}
