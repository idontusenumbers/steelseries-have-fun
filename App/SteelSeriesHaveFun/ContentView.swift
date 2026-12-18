import SwiftUI
import SteelSeriesKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("showOutputLog") private var showOutputLog = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            NavigationSplitView {
                List(model.devices, selection: $model.selection) { device in
                    DeviceRow(device: device, hasChanges: model.hasUnappliedChanges(device),
                              isActive: model.activeDevices.contains(device.id),
                              isSelected: model.selection == device.id)
                        // The row fills the whole cell so its flash has the selection's exact shape.
                        .listRowInsets(EdgeInsets())
                        .tag(device.id)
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
                    if model.devices.isEmpty {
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
    let hasChanges: Bool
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
                Text(device.displayName)
                Text("PID \(String(format: "0x%04X", device.productID)) · \(device.locationDescription)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !device.profile.isTested {
                    Text("Untested model")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }
            if hasChanges {
                Spacer()
                Circle().fill(.orange).frame(width: 7, height: 7)
                    .help("Changes not applied yet")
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
