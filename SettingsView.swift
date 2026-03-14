import SwiftUI

struct SettingsView: View {
    var manager: BluetoothManager

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Configured Devices
                VStack(alignment: .leading, spacing: 12) {
                    Label("Configured Devices", systemImage: "list.bullet")
                        .font(.headline)
                        .padding(.horizontal, 4)

                    if manager.devices.isEmpty {
                        emptyDevicesPlaceholder
                    } else {
                        devicesList
                    }
                }

                // Add Device
                VStack(alignment: .leading, spacing: 12) {
                    Label("Add Device", systemImage: "plus.circle")
                        .font(.headline)
                        .padding(.horizontal, 4)

                    let paired = manager.cachedUnaddedPairedDevices
                    if paired.isEmpty {
                        emptyPairedPlaceholder
                    } else {
                        pairedDevicesList(paired)
                    }
                }
            }
            .padding(20)
        }
        .frame(minWidth: 480, minHeight: 320)
    }

    // MARK: - Configured Devices

    @ViewBuilder
    private var emptyDevicesPlaceholder: some View {
        let content = Text("No devices configured")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)

        content.adaptiveMaterial()
    }

    @ViewBuilder
    private var devicesList: some View {
        let rows = VStack(spacing: 0) {
            ForEach(manager.devices) { device in
                DeviceSettingsRow(device: device, manager: manager)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                if device.id != manager.devices.last?.id {
                    Divider().padding(.horizontal, 16)
                }
            }
        }

        rows.adaptiveContainerMaterial()
    }

    // MARK: - Add Device

    @ViewBuilder
    private var emptyPairedPlaceholder: some View {
        let content = Text("No new paired devices found")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)

        content.adaptiveMaterial()
    }

    @ViewBuilder
    private func pairedDevicesList(_ paired: [UnaddedDevice]) -> some View {
        let rows = VStack(spacing: 0) {
            ForEach(paired) { item in
                HStack {
                    Label(item.name, systemImage: item.iconName)
                    Spacer()
                    Text(item.address)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    AddDeviceButton(manager: manager, item: item)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }

        rows.adaptiveContainerMaterial()
    }
}

// MARK: - Add Device Button

private struct AddDeviceButton: View {
    let manager: BluetoothManager
    let item: UnaddedDevice

    var body: some View {
        GlassAdaptiveButton("Add") {
            manager.addDevice(
                macAddress: item.address,
                displayName: item.name,
                iconName: item.iconName
            )
        }
    }
}

// MARK: - Device Settings Row

struct DeviceSettingsRow: View {
    let device: DeviceConfig
    var manager: BluetoothManager

    @State private var isEditing = false
    @State private var editedName = ""

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: device.iconName)
                .font(.title3)
                .frame(width: 28)

            if isEditing {
                TextField("Device Name", text: $editedName, onCommit: {
                    commitRename()
                })
                .textFieldStyle(.roundedBorder)

                GlassAdaptiveButton("Save") {
                    commitRename()
                }

                GlassAdaptiveButton("Cancel") {
                    isEditing = false
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(device.displayName)
                        .fontWeight(.medium)
                    Text(device.macAddress)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                GlassAdaptiveIconButton(systemImage: "pencil") {
                    editedName = device.displayName
                    isEditing = true
                }

                GlassAdaptiveIconButton(systemImage: "trash", role: .destructive) {
                    manager.removeDevice(device)
                }
            }
        }
    }

    private func commitRename() {
        let trimmed = editedName.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty {
            manager.renameDevice(macAddress: device.macAddress, newName: trimmed)
        }
        isEditing = false
    }
}

// MARK: - Adaptive Glass Buttons

/// A labeled button that uses Liquid Glass on macOS 26+ and bordered style on older systems.
private struct GlassAdaptiveButton: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        if #available(macOS 26.0, *) {
            Button(title, action: action)
                .buttonStyle(.glass)
        } else {
            Button(title, action: action)
                .buttonStyle(.bordered)
        }
    }
}

/// An icon button that uses Liquid Glass on macOS 26+ and borderless style on older systems.
private struct GlassAdaptiveIconButton: View {
    let systemImage: String
    let role: ButtonRole?
    let action: () -> Void

    init(systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.role = role
        self.action = action
    }

    var body: some View {
        if #available(macOS 26.0, *) {
            Button(role: role, action: action) {
                Image(systemName: systemImage)
            }
            .buttonStyle(.glass)
        } else {
            Button(role: role, action: action) {
                Image(systemName: systemImage)
                    .foregroundStyle(role == .destructive ? .red : .primary)
            }
            .buttonStyle(.borderless)
        }
    }
}

// MARK: - Adaptive Material Modifier

extension View {
    @ViewBuilder func adaptiveMaterial(cornerRadius: CGFloat = 12) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(.regularMaterial, in: .rect(cornerRadius: cornerRadius))
        }
    }

    @ViewBuilder func adaptiveContainerMaterial(cornerRadius: CGFloat = 12) -> some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer {
                self.glassEffect(in: .rect(cornerRadius: cornerRadius))
            }
        } else {
            self.background(.regularMaterial, in: .rect(cornerRadius: cornerRadius))
        }
    }
}
