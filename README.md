# BlueSwitch

A macOS menu bar app for quickly connecting and disconnecting Bluetooth devices with a single click — no need to open System Settings.

---

## Getting Started

1. Launch **BlueSwitch**.
2. A keyboard icon appears in your menu bar.
3. Click the icon to open the device menu.

Before you can manage a device, it must already be paired with your Mac via **System Settings > Bluetooth**.

---

## Usage

### Adding a Device

1. Click the BlueSwitch menu bar icon.
2. Click **Add Device**.
3. Select a paired device from the submenu. Each entry shows the device name, MAC address, and an icon based on the device type.

Only paired devices that haven't already been added to BlueSwitch are shown. If the list says "No new paired devices found", pair a device in System Settings first.

You can also add devices from the **Settings** window (see below).

### Connecting / Disconnecting

Click any device in the menu to toggle its connection. The status is shown inline:

- **Device Name** — disconnected; click to connect.
- **Device Name ✓** — connected; click to disconnect.
- **Device Name ⟳** — operation in progress; the button is disabled until it completes.

### Releasing a Device to Another Mac

When a device is connected, a **"Release "[device]" to Other Mac"** option appears beneath it. This wipes the pairing record so another Mac can claim the device without interference.

> **Note:** After releasing, your Mac will prompt you to re-pair the device the next time you want to use it.

### Removing a Device

Click **"Remove "[device]""** to stop managing a device in BlueSwitch. This only removes it from the BlueSwitch menu — the device stays paired with your Mac.

### About Window

Click **About BlueSwitch** in the menu to see the app icon, version, build number, and build timestamp (UTC).

### Settings Window

Open via **Settings...** (⌘,) in the menu. The settings window lets you:

- **View configured devices** — see all managed devices with their icon, display name, and MAC address.
- **Rename a device** — click the pencil icon next to a device, type a new name, and press Save or Enter.
- **Remove a device** — click the trash icon next to a device.
- **Add a device** — browse paired devices not yet in BlueSwitch and click "Add".

On macOS 26 (Tahoe) and later, the Settings window uses the Liquid Glass design system. On earlier versions, it falls back to standard material backgrounds and bordered buttons.

---

## Features

- **Menu bar app** — lives in the menu bar with no Dock icon.
- **One-click toggle** — connect or disconnect any configured device instantly.
- **Automatic status updates** — listens for IOBluetooth connect/disconnect notifications and polls every 5 seconds as a fallback.
- **Smart device icons** — resolves SF Symbols based on the Bluetooth device class and device name heuristics (AirPods, trackpad, mouse, keyboard, headphones, speaker, gamepad, etc.).
- **Settings window** — rename devices, add/remove devices, and view MAC addresses in a dedicated window (⌘,).
- **Release to other Mac** — hands off a device to another machine by removing the pairing record.
- **Add from paired list** — browse system-paired devices and add them with one click from the menu or the Settings window.
- **Bluetooth availability warning** — shows a "Bluetooth is Off" label when the adapter is powered down.
- **Connection error handling** — checks IOReturn status codes from connect/disconnect operations and refreshes UI to reflect actual device state on failure.
- **Liquid Glass support** — uses the Liquid Glass design system on macOS 26+; gracefully falls back on older versions.
- **About window** — shows app icon, version, build number, and UTC build timestamp.
- **Keyboard shortcuts** — Settings with **⌘,**, Quit with **⌘Q**.

---

## Architecture

| File | Purpose |
|---|---|
| `BlueSwitchApp.swift` | App entry point. Declares a `MenuBarExtra` scene with a `BluetoothManager` instance. |
| `BluetoothManager.swift` | `@Observable` class wrapping IOBluetooth. Handles device persistence (UserDefaults/JSON), connect/disconnect with IOReturn error handling, pairing-record removal, status polling, MAC address validation, SF Symbol resolution, and IOBluetooth notifications. |
| `DeviceMenuView.swift` | SwiftUI views for the menu bar dropdown: device list (`DeviceRow`), add-device submenu (`AddDeviceMenu`), settings button, and quit button. |
| `SettingsView.swift` | SwiftUI settings window UI. Lists configured devices with rename/remove controls, and shows paired devices available to add. Adapts to Liquid Glass on macOS 26+. |
| `SettingsWindowController.swift` | Singleton `NSWindow` manager that opens and reuses the settings window. |
| `AboutView.swift` | SwiftUI about window UI showing app icon, version, build number, and build timestamp. |
| `AboutWindowController.swift` | Singleton `NSWindow` manager that opens and reuses the about window. |

---

## Requirements

- macOS with Bluetooth support
- Bluetooth usage permission (prompted automatically on first launch)

---

## Privacy

- Accesses only devices already paired with your Mac.
- Stores device configuration locally via `UserDefaults`.
- No network requests. No telemetry.

---

## Troubleshooting

**"No new paired devices found"** — All paired devices are already in BlueSwitch, or no devices are paired. Pair a device in System Settings first.

**Device won't connect** — Ensure the device is powered on, in range, and that Bluetooth is enabled on your Mac. Try removing and re-adding the device in BlueSwitch, or unpairing and re-pairing in System Settings.

**Status not updating** — The app polls every 5 seconds and listens for system notifications. If status is stale, try quitting and relaunching BlueSwitch.
