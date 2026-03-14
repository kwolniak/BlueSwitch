import SwiftUI

// MARK: - Main Menu Content

struct DeviceMenuView: View {
    var manager: BluetoothManager

    var body: some View {
        // Bluetooth unavailability warning
        if !manager.isBluetoothAvailable {
            Label("Bluetooth is Off", systemImage: "bluetooth.slash")
                .foregroundStyle(.secondary)
            Divider()
        }

        // Configured device list
        if manager.devices.isEmpty {
            Text("No devices configured")
                .foregroundStyle(.secondary)
        } else {
            ForEach(manager.devices) { device in
                DeviceRow(device: device, manager: manager)
            }
        }

        Divider()

        // Add Device submenu
        AddDeviceMenu(manager: manager)

        Divider()

        Button("Settings…") {
            SettingsWindowController.shared.open(manager: manager)
        }
        .keyboardShortcut(",")

        Button("About BlueSwitch") {
            AboutWindowController.shared.open()
        }

        Button("Quit BlueSwitch") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

// MARK: - Device Row

struct DeviceRow: View {
    let device: DeviceConfig
    let manager: BluetoothManager

    private var isConnected: Bool {
        manager.connectionStatus[device.macAddress] ?? false
    }

    private var isPending: Bool {
        manager.pendingDevices.contains(device.macAddress)
    }

    var body: some View {
        // Connect / disconnect toggle button
        Button {
            manager.toggleConnection(for: device.macAddress)
        } label: {
            let status = isPending ? " ⟳" : (isConnected ? " ✓" : "")
            Label(device.displayName + status, systemImage: device.iconName)
        }
        .disabled(isPending)

        // Release button — only shown when connected; wipes pairing so another Mac can take over
        if isConnected && !isPending {
            Button("Release \"\(device.displayName)\" to Other Mac") {
                manager.releaseToOtherMac(macAddress: device.macAddress)
            }
        }

        // Remove button
        Button("Remove \"\(device.displayName)\"", role: .destructive) {
            manager.removeDevice(device)
        }
    }
}

// MARK: - Add Device Submenu

struct AddDeviceMenu: View {
    let manager: BluetoothManager

    var body: some View {
        let paired = manager.cachedUnaddedPairedDevices
        Menu("Add Device") {
            if paired.isEmpty {
                Text("No new paired devices found")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(paired) { item in
                    Button {
                        manager.addDevice(
                            macAddress: item.address,
                            displayName: item.name,
                            iconName: item.iconName
                        )
                    } label: {
                        Label(
                            "\(item.name)  \(item.address)",
                            systemImage: item.iconName
                        )
                    }
                }
            }
        }
    }
}
