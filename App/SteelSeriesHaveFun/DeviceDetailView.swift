import SwiftUI
import SteelSeriesKit

struct DeviceDetailView: View {
    @Environment(AppModel.self) private var model
    let device: MouseDevice
    @State private var measuring = false
    @State private var namingPreset = false
    @State private var presetName = ""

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
        }
        .formStyle(.grouped)
        .navigationTitle(device.displayName)
        .toolbar {
            ToolbarItemGroup {
                Menu("Presets", systemImage: "square.stack") {
                    let presets = model.presets(for: device)
                    if presets.isEmpty {
                        Text("No presets yet")
                    }
                    ForEach(presets) { preset in
                        Button(preset.name) { model.load(preset, into: device) }
                    }
                    Divider()
                    Button("Save Current Settings as Preset…") {
                        presetName = ""
                        namingPreset = true
                    }
                    if !presets.isEmpty {
                        Menu("Delete Preset") {
                            ForEach(presets) { preset in
                                Button(preset.name, role: .destructive) { model.deletePreset(preset) }
                            }
                        }
                    }
                }
                .help("Load a preset into the editor (then press Apply), or save the current settings as one")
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
        .alert("Save Preset", isPresented: $namingPreset) {
            TextField("Name", text: $presetName)
            Button("Save") { model.savePreset(named: presetName, from: device) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Saves the current CPI stages, polling rate and lighting. A preset with the same name is replaced.")
        }
        .alert("Couldn't send to the mouse", isPresented: Binding(
            get: { model.lastError != nil },
            set: { if !$0 { model.lastError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.lastError ?? "")
        }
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

                    CPIField(value: $settings.cpiStages[index], table: capability.table)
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

    private func removeStage(_ index: Int) {
        settings.cpiStages.remove(at: index)
        if settings.activeStage >= settings.cpiStages.count {
            settings.activeStage = settings.cpiStages.count - 1
        } else if settings.activeStage > index {
            settings.activeStage -= 1
        }
    }
}

/// A CPI text box that lets you type freely and only validates on Return or when it loses focus.
private struct CPIField: View {
    @Binding var value: Int
    let table: CPITable

    @State private var text = ""
    @State private var note: String?
    @FocusState private var focused: Bool

    var body: some View {
        TextField("CPI", text: $text)
            .labelsHidden()
            .frame(width: 64)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .focused($focused)
            .onSubmit(commit)
            .onChange(of: focused) { _, isFocused in if !isFocused { commit() } }
            .onChange(of: value) { _, newValue in if !focused { text = String(newValue) } }
            .onAppear { text = String(value) }
            .help(note ?? "\(table.minimum)–\(table.maximum), steps of \(table.step). Press Return to set.")
            .overlay(alignment: .bottomTrailing) {
                if let note {
                    Text(note)
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .fixedSize()
                        .offset(y: 14)
                        .transition(.opacity)
                }
            }
    }

    private func commit() {
        let parsed = table.parse(text)
        if let cpi = parsed.cpi { value = cpi }
        text = String(value)
        withAnimation { note = parsed.note }
        if parsed.note != nil {
            Task {
                try? await Task.sleep(for: .seconds(3))
                withAnimation { note = nil }
            }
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
