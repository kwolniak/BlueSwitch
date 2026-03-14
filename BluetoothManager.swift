import Foundation
import IOBluetooth
import Observation

// MARK: - Data Model

struct DeviceConfig: Codable, Identifiable, Hashable {
    var id: String { macAddress }
    let macAddress: String   // Uppercase hyphenated: "AA-BB-CC-DD-EE-FF"
    var displayName: String
    var iconName: String = "wave.3.right"  // SF Symbol for the device type
}

struct UnaddedDevice: Identifiable {
    var id: String { address }
    let name: String
    let address: String
    let iconName: String
}

// MARK: - BluetoothManager

@Observable
class BluetoothManager: NSObject {

    // MARK: Observable State

    var devices: [DeviceConfig] = []
    var connectionStatus: [String: Bool] = [:]  // macAddress -> isConnected
    var isBluetoothAvailable: Bool = false
    /// Per-device: true while a connect/disconnect operation is in flight
    var pendingDevices: Set<String> = []
    /// Paired system devices not yet added to BlueSwitch, refreshed automatically.
    var cachedUnaddedPairedDevices: [UnaddedDevice] = []

    // MARK: Private

    private let userDefaultsKey = "configuredDevices"
    private var globalConnectNotification: IOBluetoothUserNotification?
    private var disconnectNotifications: [String: IOBluetoothUserNotification] = [:]
    private var pollTimer: Timer?

    // MARK: Init / Deinit

    override init() {
        super.init()
        loadDevices()
        checkBluetoothAvailability()
        registerForConnectionNotifications()
        refreshAllConnectionStatuses()
        refreshUnaddedPairedDevices()
        startPollingTimer()
    }

    deinit {
        globalConnectNotification?.unregister()
        disconnectNotifications.values.forEach { $0.unregister() }
        pollTimer?.invalidate()
    }

    // MARK: - Bluetooth Availability

    func checkBluetoothAvailability() {
        if let controller = IOBluetoothHostController.default() {
            isBluetoothAvailable = controller.powerState == kBluetoothHCIPowerStateON
        } else {
            isBluetoothAvailable = false
        }
    }

    // MARK: - Persistence

    private func loadDevices() {
        guard let data = UserDefaults.standard.data(forKey: userDefaultsKey),
              let decoded = try? JSONDecoder().decode([DeviceConfig].self, from: data) else { return }
        devices = decoded
        refreshDeviceIcons()
    }

    /// Re-resolves SF Symbol icons for all saved devices from the live IOBluetoothDevice data.
    private func refreshDeviceIcons() {
        var changed = false
        for i in devices.indices {
            if let btDevice = IOBluetoothDevice(addressString: devices[i].macAddress) {
                let resolved = sfSymbolName(for: btDevice)
                if devices[i].iconName != resolved {
                    devices[i].iconName = resolved
                    changed = true
                }
            }
        }
        if changed { saveDevices() }
    }

    private func saveDevices() {
        if let data = try? JSONEncoder().encode(devices) {
            UserDefaults.standard.set(data, forKey: userDefaultsKey)
        }
    }

    // MARK: - Device Management

    /// Adds a device by MAC address. Accepts colons or hyphens; normalizes to uppercase hyphens.
    func addDevice(macAddress: String, displayName: String, iconName: String = "wave.3.right") {
        let normalized = normalize(macAddress)
        guard !normalized.isEmpty,
              !devices.contains(where: { $0.macAddress == normalized }) else { return }
        // Resolve icon from the live IOBluetoothDevice if available, otherwise use the provided value.
        var icon = iconName
        if let btDevice = IOBluetoothDevice(addressString: normalized) {
            icon = sfSymbolName(for: btDevice)
        }
        devices.append(DeviceConfig(macAddress: normalized, displayName: displayName, iconName: icon))
        saveDevices()
        refreshConnectionStatus(for: normalized)
        registerDisconnectNotification(for: normalized)
        refreshUnaddedPairedDevices()
    }

    func removeDevice(_ config: DeviceConfig) {
        devices.removeAll { $0.macAddress == config.macAddress }
        connectionStatus.removeValue(forKey: config.macAddress)
        pendingDevices.remove(config.macAddress)
        disconnectNotifications[config.macAddress]?.unregister()
        disconnectNotifications.removeValue(forKey: config.macAddress)
        saveDevices()
        refreshUnaddedPairedDevices()
    }

    func renameDevice(macAddress: String, newName: String) {
        guard let index = devices.firstIndex(where: { $0.macAddress == macAddress }) else { return }
        devices[index].displayName = newName
        saveDevices()
    }

    // MARK: - Connection Status

    func refreshAllConnectionStatuses() {
        checkBluetoothAvailability()
        for device in devices {
            // Do not overwrite state that is being actively managed by an in-flight operation.
            guard !pendingDevices.contains(device.macAddress) else { continue }
            refreshConnectionStatus(for: device.macAddress)
        }
    }

    func refreshConnectionStatus(for macAddress: String) {
        guard let btDevice = IOBluetoothDevice(addressString: macAddress) else {
            connectionStatus[macAddress] = false
            return
        }
        connectionStatus[macAddress] = btDevice.isConnected()
    }

    // MARK: - Connect / Disconnect

    func toggleConnection(for macAddress: String) {
        // Read live state directly from IOBluetooth rather than the cached dictionary,
        // so a stale poll result cannot cause a toggle in the wrong direction.
        let isConnected = IOBluetoothDevice(addressString: macAddress)?.isConnected() ?? false
        if isConnected {
            disconnect(macAddress: macAddress)
        } else {
            connect(macAddress: macAddress)
        }
    }

    func connect(macAddress: String) {
        guard !pendingDevices.contains(macAddress),
              let device = IOBluetoothDevice(addressString: macAddress) else { return }

        pendingDevices.insert(macAddress)

        // openConnection() is synchronous and blocking — run it off the main thread.
        // We only manage already-paired devices (added via the Add Device submenu), so
        // a bare openConnection() is sufficient; no re-pairing step is needed.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let status = device.openConnection()
            DispatchQueue.main.async {
                guard let self else { return }
                self.pendingDevices.remove(macAddress)
                if status == kIOReturnSuccess, device.isConnected() {
                    self.connectionStatus[macAddress] = true
                    self.registerDisconnectNotification(for: macAddress)
                } else {
                    self.refreshConnectionStatus(for: macAddress)
                }
            }
        }
    }

    func disconnect(macAddress: String) {
        guard !pendingDevices.contains(macAddress),
              let device = IOBluetoothDevice(addressString: macAddress) else { return }
        pendingDevices.insert(macAddress)

        // Optimistically mark as disconnected so the UI updates immediately.
        connectionStatus[macAddress] = false
        disconnectNotifications[macAddress]?.unregister()
        disconnectNotifications.removeValue(forKey: macAddress)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let status = device.closeConnection()
            DispatchQueue.main.async {
                guard let self else { return }
                self.pendingDevices.remove(macAddress)
                if status != kIOReturnSuccess {
                    self.refreshConnectionStatus(for: macAddress)
                }
            }
        }
    }

    /// Releases a device to be claimed by another Mac.
    /// Uses the private "remove" selector to wipe the pairing record so the other Mac
    /// can connect without this Mac interfering. Unlike disconnect(), this will cause
    /// macOS to show a pairing confirmation the next time this Mac reconnects.
    func releaseToOtherMac(macAddress: String) {
        guard !pendingDevices.contains(macAddress),
              let device = IOBluetoothDevice(addressString: macAddress) else { return }
        pendingDevices.insert(macAddress)

        connectionStatus[macAddress] = false
        disconnectNotifications[macAddress]?.unregister()
        disconnectNotifications.removeValue(forKey: macAddress)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            if device.responds(to: Selector(("remove"))) {
                device.perform(Selector(("remove")))
            } else {
                device.closeConnection()
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.pendingDevices.remove(macAddress)
                self.refreshConnectionStatus(for: macAddress)
            }
        }
    }

    // MARK: - Paired Device Listing (for Add Device submenu)

    /// Returns paired system devices that are not yet configured in BlueSwitch.
    func unaddedPairedDevices() -> [UnaddedDevice] {
        guard let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else {
            return []
        }
        return paired.compactMap { device in
            guard let address = device.addressString else { return nil }
            let normalized = normalize(address)
            guard !devices.contains(where: { $0.macAddress == normalized }) else { return nil }
            let name = device.name ?? address
            let icon = sfSymbolName(for: device)
            return UnaddedDevice(name: name, address: normalized, iconName: icon)
        }
    }

    /// Re-queries the system paired-device list and updates the tracked property
    /// so that SwiftUI views depending on it are refreshed.
    func refreshUnaddedPairedDevices() {
        cachedUnaddedPairedDevices = unaddedPairedDevices()
    }

    // MARK: - IOBluetooth Notifications

    private func registerForConnectionNotifications() {
        globalConnectNotification = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(deviceDidConnect(_:device:))
        )
        // Also register disconnect notifications for devices already connected at launch
        for device in devices {
            registerDisconnectNotification(for: device.macAddress)
        }
    }

    private func registerDisconnectNotification(for macAddress: String) {
        guard let btDevice = IOBluetoothDevice(addressString: macAddress),
              btDevice.isConnected() else { return }
        // Unregister any existing notification for this address before registering a new
        // one to prevent leaking IOBluetoothUserNotification objects.
        disconnectNotifications[macAddress]?.unregister()
        let notification = btDevice.register(
            forDisconnectNotification: self,
            selector: #selector(deviceDidDisconnect(_:device:))
        )
        disconnectNotifications[macAddress] = notification
    }

    @objc private func deviceDidConnect(
        _ notification: IOBluetoothUserNotification,
        device: IOBluetoothDevice
    ) {
        guard let address = device.addressString else { return }
        let normalized = normalize(address)
        // A newly paired device triggers a connect notification — refresh the
        // Add Device list so it appears immediately even if it's not in our
        // configured list yet.
        refreshUnaddedPairedDevices()
        guard devices.contains(where: { $0.macAddress == normalized }) else { return }
        connectionStatus[normalized] = true
        // Unregister any stale notification before registering the new one.
        disconnectNotifications[normalized]?.unregister()
        let disconnectNotif = device.register(
            forDisconnectNotification: self,
            selector: #selector(deviceDidDisconnect(_:device:))
        )
        disconnectNotifications[normalized] = disconnectNotif
    }

    @objc private func deviceDidDisconnect(
        _ notification: IOBluetoothUserNotification,
        device: IOBluetoothDevice
    ) {
        guard let address = device.addressString else { return }
        let normalized = normalize(address)
        connectionStatus[normalized] = false
        disconnectNotifications[normalized]?.unregister()
        disconnectNotifications.removeValue(forKey: normalized)
    }

    // MARK: - Polling Timer

    private func startPollingTimer() {
        pollTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.refreshAllConnectionStatuses()
            self?.refreshUnaddedPairedDevices()
        }
    }

    // MARK: - Helpers

    /// Normalizes a MAC address to uppercase with hyphens: "AA-BB-CC-DD-EE-FF"
    private func normalize(_ macAddress: String) -> String {
        let cleaned = macAddress.uppercased().replacingOccurrences(of: ":", with: "-")
        let pattern = "^[0-9A-F]{2}(-[0-9A-F]{2}){5}$"
        guard cleaned.range(of: pattern, options: .regularExpression) != nil else { return "" }
        return cleaned
    }

    /// Returns an SF Symbol name for a Bluetooth device based on its device class and name.
    func sfSymbolName(for btDevice: IOBluetoothDevice) -> String {
        let major = btDevice.deviceClassMajor
        let minor = btDevice.deviceClassMinor
        let name = (btDevice.name ?? "").lowercased()

        // Name-based heuristics for Apple products that share the same device class
        if name.contains("airpods") {
            if name.contains("max") {
                return "headphones"
            }
            return "airpods.gen3"
        }
        if name.contains("trackpad") || name.contains("touch pad") || name.contains("touchpad") {
            return "rectangle.and.hand.point.up.left.fill"
        }
        if name.contains("mouse") {
            return "magicmouse"
        }
        if name.contains("keyboard") {
            return "keyboard"
        }

        // Bluetooth class-based mapping
        switch UInt32(major) {
        case UInt32(kBluetoothDeviceClassMajorAudio):
            switch UInt32(minor) {
            case UInt32(kBluetoothDeviceClassMinorAudioHeadphones):
                return "headphones"
            case UInt32(kBluetoothDeviceClassMinorAudioHeadset),
                 UInt32(kBluetoothDeviceClassMinorAudioHandsFree):
                return "headphones"
            case UInt32(kBluetoothDeviceClassMinorAudioLoudspeaker),
                 UInt32(kBluetoothDeviceClassMinorAudioHiFi):
                return "hifispeaker"
            case UInt32(kBluetoothDeviceClassMinorAudioMicrophone):
                return "mic"
            default:
                return "hifispeaker"
            }

        case UInt32(kBluetoothDeviceClassMajorPeripheral):
            switch UInt32(minor) {
            case UInt32(kBluetoothDeviceClassMinorPeripheral1Keyboard):
                return "keyboard"
            case UInt32(kBluetoothDeviceClassMinorPeripheral1Pointing):
                return "computermouse"
            case UInt32(kBluetoothDeviceClassMinorPeripheral1Combo):
                return "keyboard"
            case UInt32(kBluetoothDeviceClassMinorPeripheral2Gamepad),
                 UInt32(kBluetoothDeviceClassMinorPeripheral2Joystick):
                return "gamecontroller"
            default:
                return "keyboard"
            }

        case UInt32(kBluetoothDeviceClassMajorComputer):
            return "desktopcomputer"

        case UInt32(kBluetoothDeviceClassMajorPhone):
            return "iphone"

        case UInt32(kBluetoothDeviceClassMajorImaging):
            return "printer"

        case UInt32(kBluetoothDeviceClassMajorWearable):
            return "applewatch"

        default:
            return "wave.3.right"
        }
    }
}
