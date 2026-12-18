import SwiftUI
import SteelSeriesKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("showOutputLog") private var showOutputLog = false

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
                                // The row fills the whole cell so its flash has the selection's exact shape.
                                .listRowInsets(EdgeInsets())
                                .tag(device.id)
                                .contextMenu {
                                    if model.hasSavedSettings(device), let key = device.storageKey {
                                        Button("Forget Saved Settings") { model.forget(key: key) }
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
    /// The mouse is moving or clicking right now.
    let isActive: Bool
    /// Selected rows already use the accent background (gray when the window isn't focused), so
    /// their highlight is white when focused and dark gray when not.
    let isSelected: Bool
    @Environment(\.appearsActive) private var windowFocused

    /// `-debugFlashAllRows YES` keeps every row highlighted, for checking the look.
    private var showsActivity: Bool { isActive || UserDefaults.standard.bool(forKey: "debugFlashAllRows") }

    private var highlight: Color {
        guard isSelected else { return .accentColor }
        return windowFocused ? .white : Color(white: 0.2)
    }

    var body: some View {
        HStack {
            Image(systemName: "computermouse.fill")
                .symbolEffect(.bounce, value: isActive)
                .foregroundStyle(isActive && !isSelected ? Color.accentColor : .primary)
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
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            // Same shape as the sidebar's selection highlight.
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(highlight.opacity(showsActivity ? (isSelected ? 0.45 : 0.35) : 0))
                // The selection is drawn 5 pt wider than the cell on each side.
                .padding(.horizontal, -5)
                .animation(showsActivity ? .easeOut(duration: 0.08) : .easeIn(duration: 0.4), value: showsActivity)
        }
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
                Text(saved.name)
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
