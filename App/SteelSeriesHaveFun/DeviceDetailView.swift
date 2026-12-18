import SwiftUI
import SteelSeriesKit

struct DeviceDetailView: View {
    @Environment(AppModel.self) private var model
    let device: MouseDevice
    @State private var namingPreset = false
    @State private var presetName = ""
    /// The send waiting for the one-time "untested model" confirmation.
    @State private var pendingSend: PendingSend?

    enum PendingSend: Identifiable {
        case apply, save, action(SettingSpec)
        case saveTo([MouseDevice])
        var id: String {
            switch self {
            case .apply: "apply"
            case .save: "save"
            case .action(let spec): spec.name
            case .saveTo(let devices): "saveTo:" + devices.map(\.id).joined(separator: ",")
            }
        }
    }

    /// Connected mice of the same model, this one first.
    private var sameModelMice: [MouseDevice] {
        let same = model.devices.filter { $0.profile.key == device.profile.key }
        return same.filter { $0.id == device.id } + same.filter { $0.id != device.id }
    }

    private var settings: Binding<DeviceSettings> {
        Binding(
            get: { model.settings[device.id] ?? .initial(for: device.profile) },
            set: { model.settings[device.id] = $0 }
        )
    }

    private var groups: [(title: String, specs: [SettingSpec])] {
        let editable = device.profile.editableSettings
        return SettingGroup.allCases.compactMap { group in
            let specs = editable.filter { SettingGroup(spec: $0) == group }
            return specs.isEmpty ? nil : (group.title, specs)
        }
    }

    var body: some View {
        Form {
            Section {
                MouseNameField(device: device)
                LabeledContent("Model", value: device.profile.name)
                LabeledContent("Product ID", value: String(format: "0x%04X", device.productID))
                LabeledContent("Firmware", value: device.firmwareDescription)
                LabeledContent("USB location", value: device.locationDescription)
                if let keys = model.pendingIdentity[device.id] {
                    IdentityPrompt(device: device, keys: keys)
                } else if let record = model.record(for: device), device.serialNumber == nil,
                          !model.alternatives(for: device).isEmpty {
                    HStack {
                        Text("Recognized as \(record.label).")
                            .foregroundStyle(.secondary)
                        Button("Not This Mouse?") { model.reconsider(device) }
                            .buttonStyle(.link)
                    }
                    .font(.callout)
                } else if model.neverApplied.contains(device.id) {
                    Label {
                        Text("Not set by this app yet. Mice can't report their settings, so the values shown may not match the mouse. Press Apply to be sure.")
                    } icon: {
                        Image(systemName: "info.circle").foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
                if !device.profile.isTested {
                    Label {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Untested model. Support comes from rivalcfg and hasn't been tried with this app on real hardware. Use at your own risk.")
                            Button("This Mouse Works…") { reportWorking() }
                                .help("Opens a pre-filled GitHub issue saying this model works, so it can be marked as tested")
                        }
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    .font(.callout)
                }
            }

            ForEach(groups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.specs) { spec in
                        SettingEditor(spec: spec, settings: settings) { send(.action(spec)) }
                    }
                    if group.title == SettingGroup.lighting.title {
                        if device.profile.settings.contains(where: \.hasBrightnessByte) {
                            BrightnessEditor(brightness: Binding(
                                get: { settings.wrappedValue.brightness ?? 100 },
                                set: { settings.wrappedValue.brightness = $0 }
                            ))
                        }
                        Button("Turn All Lights Off") { turnLightsOff() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: model.menuRequest) { _, request in
            guard let request else { return }
            model.menuRequest = nil
            switch request {
            case .apply: send(.apply)
            case .save: if model.canSave(device) { send(.save) }
            case .saveToAll: send(.saveTo(sameModelMice))
            case .reset: model.resetToDefaults(device)
            }
        }
        .navigationTitle(model.label(for: device))
        .toolbar {
            ToolbarItemGroup {
                if !device.profile.isTested {
                    Text("Untested model")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.orange.opacity(0.3), in: Capsule())
                        .help("This model's support comes from rivalcfg and hasn't been tested with this app. Use at your own risk.")
                }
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
                .help("Load a preset into the editor (then press Apply), or save the current settings as one. To send what's on screen to several mice, use Save To.")
                Button("Reset to Defaults") { model.resetToDefaults(device) }
                    .help("Fill in rivalcfg's default settings (nothing is sent until you press Apply)")
                Button("Apply") { send(.apply) }
                    .help("Send these settings to the mouse")
                if device.profile.saveCommand != nil {
                    Button("Save to Mouse") { send(.save) }
                        // Saving stores what the mouse is running, so unapplied edits would be lost.
                        .disabled(!model.canSave(device))
                        .help(model.canSave(device)
                              ? "Store the applied settings in the mouse's onboard memory"
                              : "Apply your changes first")
                    Menu("Save To", systemImage: "square.and.arrow.down.on.square") {
                        ForEach(sameModelMice) { mouse in
                            Button(mouse.id == device.id
                                   ? "\(model.label(for: mouse)) (this mouse)"
                                   : model.label(for: mouse)) {
                                send(.saveTo([mouse]))
                            }
                        }
                        if sameModelMice.count > 1 {
                            Divider()
                            Button("All \(sameModelMice.count) \(device.profile.name) Mice") { send(.saveTo(sameModelMice)) }
                        }
                        let others = model.devices.count - sameModelMice.count
                        if others > 0 {
                            Divider()
                            Text("\(others) other mouse model\(others == 1 ? "" : "s") can't take these settings")
                        }
                    }
                    .help("Apply the settings on screen to these mice and save them to each one's memory. No preset needed.")
                }
            }
        }
        .disabled(model.isBusy)
        .confirmationDialog("Send to an untested mouse?", isPresented: Binding(
            get: { pendingSend != nil },
            set: { if !$0 { pendingSend = nil } }
        ), presenting: pendingSend) { pending in
            Button("Send") {
                model.confirmUntested(device)
                perform(pending)
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Support for the \(device.profile.name) comes from rivalcfg's protocol notes and tests, but it hasn't been tried with this app on a real mouse. Wrong bytes could misconfigure it. You're sending at your own risk. You'll only be asked once for this model.")
        }
        .alert("Save Preset", isPresented: $namingPreset) {
            TextField("Name", text: $presetName)
            Button("Save") { model.savePreset(named: presetName, from: device) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Saves all the current settings. A preset with the same name is replaced.")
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

    /// Opens a pre-filled "this model works" issue on GitHub. It only carries the model, product
    /// ID, firmware and app/macOS versions; the user reviews and submits it with their account.
    private func reportWorking() {
        let info = Bundle.main.infoDictionary
        let appVersion = info?["CFBundleShortVersionString"] as? String ?? "?"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        var components = URLComponents(string: "https://github.com/idontusenumbers/steelseries-have-fun/issues/new")!
        components.queryItems = [
            URLQueryItem(name: "template", value: "tested-mouse.yml"),
            URLQueryItem(name: "title", value: "Works: \(device.model.name)"),
            URLQueryItem(name: "profile", value: device.profile.key),
            URLQueryItem(name: "model", value: device.model.name),
            URLQueryItem(name: "product-id", value: String(format: "0x%04X", device.productID)),
            URLQueryItem(name: "firmware", value: device.firmwareDescription),
            URLQueryItem(name: "app-version", value: appVersion),
            URLQueryItem(name: "macos", value: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"),
        ]
        if let url = components.url { NSWorkspace.shared.open(url) }
    }

    private func send(_ pending: PendingSend) {
        if model.needsUntestedConfirmation(device) {
            pendingSend = pending
        } else {
            perform(pending)
        }
    }

    private func perform(_ pending: PendingSend) {
        Task {
            switch pending {
            case .apply: await model.apply(device)
            case .save: await model.saveToMouse(device)
            case .action(let spec): await model.runAction(spec, on: device)
            case .saveTo(let targets): await model.applyAndSave(from: device, to: targets)
            }
        }
    }

    private func turnLightsOff() {
        for spec in device.profile.editableSettings {
            switch spec.valueType {
            case .rgbColor, .rgbGradient, .rgbGradientV2: settings.wrappedValue[spec.name] = .color(.off)
            case .reactiveRGBColor: settings.wrappedValue[spec.name] = .reactive(nil)
            default: break
            }
        }
    }
}

/// Where a setting goes in the editor.
enum SettingGroup: CaseIterable {
    case sensitivity, performance, lighting, other

    init(spec: SettingSpec) {
        let name = spec.name
        if spec.isSensitivity {
            self = .sensitivity
        } else if name.contains("polling") || name.contains("lift_off") {
            self = .performance
        } else if [.rgbColor, .reactiveRGBColor, .rgbGradient, .rgbGradientV2].contains(spec.valueType)
                    || ["light", "color", "effect", "brightness", "rainbow"].contains(where: name.contains) {
            self = .lighting
        } else {
            self = .other
        }
    }

    var title: String {
        switch self {
        case .sensitivity: "Sensitivity (CPI)"
        case .performance: "Performance"
        case .lighting: "Lighting"
        case .other: "Other"
        }
    }
}

/// The control for one setting, chosen by its rivalcfg value type.
private struct SettingEditor: View {
    let spec: SettingSpec
    @Binding var settings: DeviceSettings
    let runAction: () -> Void

    private var value: SettingValue? { settings[spec.name] }

    var body: some View {
        Group {
            switch spec.valueType {
            case .multiDPIRange, .multiDPIRangeChoice, .multiDPIRangeChoiceXY:
                if let table = CPITable(spec: spec) {
                    PresetsEditor(spec: spec, table: table, value: presetsBinding)
                }
            case .range, .rangeChoice:
                if spec.isSensitivity, let table = CPITable(spec: spec) {
                    HStack {
                        Text(spec.label).frame(minWidth: 140, alignment: .leading)
                        CPISlider(table: table, value: numberBinding)
                        CPIField(value: numberBinding, table: table)
                        Text("CPI").foregroundStyle(.secondary)
                    }
                } else {
                    NumberEditor(spec: spec, value: numberBinding)
                }
            case .choice:
                ChoiceEditor(spec: spec, selection: choiceBinding)
            case .rgbColor:
                ColorPicker(spec.label, selection: colorBinding, supportsOpacity: false)
            case .reactiveRGBColor:
                HStack {
                    Toggle(spec.label, isOn: reactiveOnBinding)
                    Spacer()
                    ColorPicker("", selection: colorBinding, supportsOpacity: false)
                        .labelsHidden()
                        .disabled(!reactiveOnBinding.wrappedValue)
                }
            case .rgbGradient, .rgbGradientV2:
                GradientEditor(spec: spec, value: valueBinding)
            case .none:
                LabeledContent(spec.label) {
                    Button("Send Now", action: runAction)
                }
            case .buttons:
                EmptyView()
            }
        }
        .help(spec.description)
    }

    private var valueBinding: Binding<SettingValue?> {
        Binding(get: { settings[spec.name] }, set: { settings[spec.name] = $0 })
    }

    private var presetsBinding: Binding<(presets: [DPIPreset], active: Int)> {
        Binding(
            get: {
                if case .presets(let p, let a) = value { return (p, a) }
                return ([DPIPreset(800)], 0)
            },
            set: { settings[spec.name] = .presets($0.presets, active: $0.active) }
        )
    }

    private var numberBinding: Binding<Int> {
        Binding(
            get: { if case .number(let n) = value { n } else { spec.defaultValue.int ?? 0 } },
            set: { settings[spec.name] = .number($0) }
        )
    }

    private var choiceBinding: Binding<String> {
        Binding(
            get: { if case .choice(let c) = value { c } else { spec.defaultValue.keyString } },
            set: { settings[spec.name] = .choice($0) }
        )
    }

    private var colorBinding: Binding<Color> {
        Binding(
            get: {
                switch value {
                case .color(let c), .reactive(let c?): Color(rgb: c)
                default: Color(rgb: .off)
                }
            },
            set: {
                let rgb = RGB(color: $0)
                settings[spec.name] = spec.valueType == .reactiveRGBColor ? .reactive(rgb) : .color(rgb)
            }
        )
    }

    private var reactiveOnBinding: Binding<Bool> {
        Binding(
            get: { if case .reactive(let c) = value { c != nil } else { false } },
            set: { settings[spec.name] = .reactive($0 ? RGB(red: 255, green: 0, blue: 0) : nil) }
        )
    }
}

private struct BrightnessEditor: View {
    @Binding var brightness: Int

    var body: some View {
        HStack {
            Text("Brightness").frame(minWidth: 140, alignment: .leading)
            Slider(value: Binding(get: { Double(brightness) }, set: { brightness = Int($0.rounded()) }),
                   in: 0...100, step: 1)
                .labelsHidden()
            Text("\(brightness)%").monospacedDigit().frame(width: 44, alignment: .trailing)
        }
        .help("LED brightness. The scale is adjusted so each step looks about even; 0% turns the LEDs off.")
    }
}

private struct ChoiceEditor: View {
    let spec: SettingSpec
    @Binding var selection: String

    var body: some View {
        let choices = spec.choices.map(\.key)
        let segmented = choices.count <= 5 && choices.allSatisfy { $0.count <= 6 }
        Picker(spec.label, selection: $selection) {
            ForEach(choices, id: \.self) { Text(title(for: $0)).tag($0) }
        }
        .modify { picker in
            if segmented { picker.pickerStyle(.segmented) } else { picker.pickerStyle(.menu) }
        }
    }

    private func title(for key: String) -> String {
        if spec.name.contains("polling"), let hz = Int(key) { return hz.formatted() + " Hz" }
        return key.replacingOccurrences(of: "-", with: " ").capitalized
    }
}

private struct NumberEditor: View {
    let spec: SettingSpec
    @Binding var value: Int

    private var range: (start: Int, stop: Int, step: Int) { spec.inputRange ?? (0, 100, 1) }
    /// The unit from the description, e.g. "(minutes)".
    private var unit: String {
        guard let open = spec.description.lastIndex(of: "("), let close = spec.description.lastIndex(of: ")"),
              open < close else { return "" }
        return String(spec.description[spec.description.index(after: open)..<close])
    }

    var body: some View {
        HStack {
            Text(spec.label).frame(minWidth: 140, alignment: .leading)
            Slider(value: Binding(get: { Double(value) }, set: { value = Int($0) }),
                   in: Double(range.start)...Double(max(range.stop, range.start + 1)),
                   step: Double(max(range.step, 1)))
                .labelsHidden()
            Text("\(value)\(unit.isEmpty ? "" : " " + unit)")
                .monospacedDigit()
                .frame(minWidth: 70, alignment: .trailing)
            Stepper("", value: $value, in: range.start...max(range.stop, range.start), step: max(range.step, 1))
                .labelsHidden()
        }
    }
}

private struct GradientEditor: View {
    let spec: SettingSpec
    @Binding var value: SettingValue?

    var body: some View {
        HStack {
            Text(spec.label)
            Spacer()
            Picker("", selection: isGradient) {
                Text("Solid").tag(false)
                Text("Gradient").tag(true)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 160)
            if case .gradient(let g) = value {
                HStack(spacing: 2) {
                    ForEach(g.stops.indices, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2).fill(Color(rgb: g.stops[i].color)).frame(width: 12, height: 16)
                    }
                }
                .help("rivalcfg's default gradient. Editing gradients isn't supported yet.")
            } else {
                ColorPicker("", selection: color, supportsOpacity: false).labelsHidden()
            }
        }
    }

    private var isGradient: Binding<Bool> {
        Binding(
            get: { if case .gradient = value { true } else { false } },
            set: { gradient in
                if gradient {
                    value = (try? SettingValue.parse(spec.defaultValue, for: spec)).flatMap {
                        if case .gradient = $0 { $0 } else { nil }
                    } ?? .gradient(Gradient(stops: [
                        GradientStop(position: 0, color: RGB(red: 255, green: 0, blue: 0)),
                        GradientStop(position: 33, color: RGB(red: 0, green: 255, blue: 0)),
                        GradientStop(position: 66, color: RGB(red: 0, green: 0, blue: 255)),
                    ]))
                } else {
                    value = .color(.off)
                }
            }
        )
    }

    private var color: Binding<Color> {
        Binding(
            get: { if case .color(let c) = value { Color(rgb: c) } else { Color(rgb: .off) } },
            set: { value = .color(RGB(color: $0)) }
        )
    }
}

/// CPI presets: one row per preset, with the active one marked.
private struct PresetsEditor: View {
    let spec: SettingSpec
    let table: CPITable
    @Binding var value: (presets: [DPIPreset], active: Int)

    var body: some View {
        ForEach(value.presets.indices, id: \.self) { index in
            HStack {
                Button {
                    value.active = index
                } label: {
                    Image(systemName: value.active == index ? "largecircle.fill.circle" : "circle")
                }
                .buttonStyle(.borderless)
                .help("Make this the active stage")

                Text("Stage \(index + 1)").frame(width: 60, alignment: .leading)
                CPISlider(table: table, value: cpiBinding(index))
                CPIField(value: cpiBinding(index), table: table)
                Text("CPI").foregroundStyle(.secondary)

                Button {
                    remove(index)
                } label: {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.borderless)
                .disabled(value.presets.count <= 1)
                .help("Remove stage")
            }
        }
        HStack {
            Button("Add Stage", systemImage: "plus") {
                value.presets.append(value.presets.last ?? DPIPreset(800))
            }
            .disabled(value.presets.count >= spec.maxPresetCount)
            Spacer()
            Text("\(table.minimum)–\(table.maximum) CPI, up to \(spec.maxPresetCount) stages. The filled circle marks the active stage; the mouse's CPI button cycles through them.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }

    /// Edits X and Y together.
    private func cpiBinding(_ index: Int) -> Binding<Int> {
        Binding(
            get: { value.presets[index].x },
            set: { value.presets[index] = DPIPreset($0) }
        )
    }

    private func remove(_ index: Int) {
        value.presets.remove(at: index)
        if value.active >= value.presets.count {
            value.active = value.presets.count - 1
        } else if value.active > index {
            value.active -= 1
        }
    }
}

private struct CPISlider: View {
    let table: CPITable
    @Binding var value: Int

    var body: some View {
        Slider(value: Binding(get: { Double(value) }, set: { value = table.nearestCPI(to: Int($0)) }),
               in: Double(table.minimum)...Double(table.maximum))
            .labelsHidden()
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
            // Saved as you type: clicking another mouse in the sidebar replaces this view before
            // a focus-loss commit would run, which dropped the name.
            .onChange(of: text) { _, _ in commit() }
            .onChange(of: value) { _, newValue in if !focused { text = String(newValue) } }
            .onAppear { text = String(value) }
            .help(note ?? "\(table.minimum)–\(table.maximum) CPI. Press Return to set.")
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

extension View {
    @ViewBuilder func modify(@ViewBuilder _ transform: (Self) -> some View) -> some View { transform(self) }
}

extension Color {
    init(rgb: RGB) {
        self.init(.sRGB, red: Double(rgb.red) / 255, green: Double(rgb.green) / 255, blue: Double(rgb.blue) / 255)
    }
}

extension RGB {
    init(color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        func byte(_ v: CGFloat) -> UInt8 { UInt8((min(max(v, 0), 1) * 255).rounded()) }
        self.init(red: byte(ns.redComponent), green: byte(ns.greenComponent), blue: byte(ns.blueComponent))
    }
}

/// Asks which remembered mouse a newly connected one is, when it could be several.
private struct IdentityPrompt: View {
    @Environment(AppModel.self) private var model
    let device: MouseDevice
    let keys: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Which mouse is this?", systemImage: "questionmark.circle")
                .font(.headline)
            Text("This \(device.profile.name) has no serial number, and the app remembers more than one. Move it and watch which sidebar icon jiggles.")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack {
                ForEach(keys, id: \.self) { key in
                    if let saved = model.savedMouse(key) {
                        Button(title(for: saved)) { model.identify(device, as: key) }
                    }
                }
                Button("New Mouse") { model.identify(device, as: nil) }
            }
        }
    }

    private func title(for saved: SavedMouse) -> String {
        if let nickname = saved.nickname { return nickname }
        guard let date = saved.lastApplied else { return saved.name }
        return "\(saved.name), set \(date.formatted(.relative(presentation: .named)))"
    }
}

/// The mouse's name, saved as you type. Empty means the model name.
private struct MouseNameField: View {
    @Environment(AppModel.self) private var model
    let device: MouseDevice
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Name", text: $text, prompt: Text(device.displayName))
            .focused($focused)
            // Saved as you type: clicking another mouse in the sidebar replaces this view before
            // a focus-loss commit would run, which dropped the name.
            .onChange(of: text) { _, _ in commit() }
            .onAppear { text = model.record(for: device)?.nickname ?? "" }
            .onChange(of: model.record(for: device)?.nickname) { _, name in
                if !focused { text = name ?? "" }
            }
            .help("A name like \"Daily\" or \"Spare\", shown in the sidebar and used to tell identical mice apart")
    }

    private func commit() {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name != (model.record(for: device)?.nickname ?? "") else { return }
        if name.isEmpty {
            if let key = model.record(for: device)?.key { model.rename(savedKey: key, to: "") }
        } else {
            model.rename(device, to: name)
        }
    }
}
