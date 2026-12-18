import SwiftUI
import SteelSeriesKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("showOutputLog") private var showOutputLog = false

    enum RenameTarget: Identifiable {
        case device(MouseDevice), saved(String)
        var id: String {
            switch self {
            case .device(let device): "device:" + device.id
            case .saved(let key): "saved:" + key
            }
        }
    }
    @State private var renaming: RenameTarget?
    @State private var renameText = ""

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            NavigationSplitView {
                List(selection: $model.selection) {
                    Section(model.disconnectedSavedMice.isEmpty ? "" : "Connected") {
                        ForEach(model.devices) { device in
                            DeviceRow(device: device, label: model.label(for: device),
                                      hasChanges: model.hasUnappliedChanges(device),
                                      isSaved: model.hasSavedSettings(device),
                                      isActive: model.activeDevices.contains(device.id),
                                      isSelected: model.selection == device.id)
                                .tag(device.id)
                                .contextMenu {
                                    Button("Name This Mouse…") {
                                        renameText = model.record(for: device)?.nickname ?? ""
                                        renaming = .device(device)
                                    }
                                    if let record = model.record(for: device) {
                                        Button("Forget This Mouse") { model.forget(key: record.key) }
                                    }
                                }
                        }
                    }
                    if !model.disconnectedSavedMice.isEmpty {
                        Section("Not Connected") {
                            ForEach(model.disconnectedSavedMice) { saved in
                                SavedMouseRow(saved: saved) { model.forget(key: saved.key) }
                                    .selectionDisabled()
                                    .contextMenu {
                                        Button("Name This Mouse…") {
                                            renameText = saved.nickname ?? ""
                                            renaming = .saved(saved.key)
                                        }
                                        Button("Forget This Mouse") { model.forget(key: saved.key) }
                                    }
                            }
                        }
                    }
                }
                .navigationSplitViewColumnWidth(min: 200, ideal: 240)
                .safeAreaInset(edge: .bottom) {
                    if !model.activityAvailable && !model.devices.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Allow Input Monitoring to see which mouse is moving.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button("Open Settings…") { model.requestInputMonitoring() }
                                .controlSize(.small)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .overlay {
                    if model.devices.isEmpty && model.disconnectedSavedMice.isEmpty {
                        ContentUnavailableView("No Mice Connected",
                                               systemImage: "computermouse",
                                               description: Text("Plug in a supported SteelSeries mouse."))
                    }
                }
            } detail: {
                VSplitView {
                    Group {
                        if let device = model.selectedDevice {
                            DeviceDetailView(device: device)
                                .id(device.id)
                        } else {
                            ContentUnavailableView("Select a Mouse", systemImage: "computermouse")
                        }
                    }
                    .frame(minHeight: 300)
                    if showOutputLog {
                        LogView()
                            .frame(minHeight: 120, idealHeight: 180)
                    }
                }
            }
        }
        .alert("Name This Mouse", isPresented: Binding(
            get: { renaming != nil }, set: { if !$0 { renaming = nil } }
        ), presenting: renaming) { target in
            TextField("Name", text: $renameText)
            Button("Save") {
                switch target {
                case .device(let device): model.rename(device, to: renameText)
                case .saved(let key): model.rename(savedKey: key, to: renameText)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("For example \"Daily\" or \"Spare\". The name is shown in the sidebar and used to tell identical mice apart when they're plugged back in.")
        }
        .toolbar {
            if model.dryRun {
                ToolbarItem(placement: .navigation) {
                    Text("Dry run")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.yellow.opacity(0.35), in: Capsule())
                        .help("View › Dry Run is on: Apply and Save only log the bytes")
                }
            }
        }
    }
}

struct DeviceRow: View {
    let device: MouseDevice
    let label: String
    let hasChanges: Bool
    /// The app remembers settings for this mouse.
    let isSaved: Bool
    /// The mouse is moving or clicking right now: its icon jiggles.
    let isActive: Bool
    let isSelected: Bool

    var body: some View {
        HStack {
            // Jiggles only while reports are arriving and stops as soon as they do: the angle is
            // computed per frame, so there's no fixed-length animation to finish or queue up.
            TimelineView(.animation(paused: !isActive)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                Image(systemName: "computermouse.fill")
                    .rotationEffect(.degrees(isActive ? sin(t * 40) * 25 : 0))
                    .offset(x: isActive ? sin(t * 27) * 2 : 0)
                    .scaleEffect(isActive ? 1.2 : 1)
            }
            VStack(alignment: .leading) {
                Text(label)
                if let serial = device.serialNumber {
                    Text("Serial \(serial)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !device.profile.isTested {
                    Text("Untested model")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
            if hasChanges {
                Circle().fill(.orange).frame(width: 7, height: 7)
                    .help("Changes not applied yet")
            }
            if isSaved {
                SavedBadge()
            }
        }
        .padding(.vertical, 2)
        .help(isActive ? "This mouse is moving" : "")
    }
}

/// Marks a mouse whose settings the app remembers.
struct SavedBadge: View {
    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.caption)
            .foregroundStyle(.secondary)
            .help("This app remembers settings for this mouse")
    }
}

/// A greyed-out row for a remembered mouse that isn't plugged in.
struct SavedMouseRow: View {
    let saved: SavedMouse
    let forget: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "computermouse")
            VStack(alignment: .leading) {
                Text(saved.label)
                if let serial = saved.serialNumber {
                    Text("Serial \(serial)").font(.caption)
                }
            }
            Spacer(minLength: 0)
            SavedBadge()
            Button {
                forget()
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.borderless)
            .help("Forget this mouse's saved settings")
        }
        .foregroundStyle(.tertiary)
        .padding(.vertical, 4)
        .help("Not connected. Saved settings are kept until you forget the mouse.")
    }
}
