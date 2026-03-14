# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Run

This is a macOS menu bar app built with Xcode. No external package dependencies.

```bash
# Build
xcodebuild -project BlueSwitch.xcodeproj -scheme BlueSwitch -configuration Debug build

# Build release
xcodebuild -project BlueSwitch.xcodeproj -scheme BlueSwitch -configuration Release build
```

No test target exists. No linter is configured.

## Architecture

**BlueSwitch** is a menu bar-only macOS app (no Dock icon) for quickly toggling Bluetooth device connections without opening System Settings.

### Key design decisions

- **Menu bar app**: Uses SwiftUI `MenuBarExtra` as the sole UI entry point (`BlueSwitchApp.swift`)
- **IOBluetooth, not CoreBluetooth**: Uses the IOBluetooth framework for classic Bluetooth device management (connect/disconnect paired devices). CoreBluetooth is for BLE and would not work here.
- **`@Observable` pattern**: `BluetoothManager` is the single source of truth, observed by all views
- **Hybrid SwiftUI + AppKit**: Views are SwiftUI; `SettingsWindowController` uses `NSWindow`/`NSHostingView` to open a standalone settings window from the menu bar
- **MainActor isolation**: `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` is set project-wide
- **Adaptive UI**: `adaptiveMaterial()` and `adaptiveContainerMaterial()` View extensions centralize `#available(macOS 26.0, *)` checks for Liquid Glass vs material fallbacks. `GlassAdaptiveButton` and `GlassAdaptiveIconButton` private structs in `SettingsView.swift` do the same for button styles (`.glass` on macOS 26+, `.bordered`/`.borderless` on older)

### Source files

| File | Role |
|------|------|
| `BlueSwitch/BlueSwitchApp.swift` | App entry point, creates `MenuBarExtra` scene |
| `BluetoothManager.swift` | All Bluetooth logic: discovery, connect/disconnect, status polling, notification listeners, UserDefaults persistence |
| `DeviceMenuView.swift` | Menu bar dropdown UI (device list, connect toggles, add device submenu) |
| `SettingsView.swift` | Settings window UI (rename devices, add/remove devices) |
| `SettingsWindowController.swift` | Singleton `NSWindow` manager for the settings window |
| `AboutView.swift` | About window UI (app icon, version, build timestamp) |
| `AboutWindowController.swift` | Singleton `NSWindow` manager for the about window |

Note: Most Swift files live at the **project root**, not inside the `BlueSwitch/` folder.

### Data flow

1. `BluetoothManager` discovers paired devices via `IOBluetoothDevice.pairedDevices()`
2. User-configured devices are persisted as JSON in `UserDefaults` (key: `"configuredDevices"`)
3. Connection status updates come from two sources: IOBluetooth notifications and a 5-second polling timer (which also refreshes the unadded paired devices list)
4. MAC addresses are normalized to uppercase hyphen-separated format (e.g., `AA-BB-CC-DD-EE-FF`)

### Important implementation details

- **"Release to other Mac"** checks `device.responds(to: Selector("remove"))` and calls the private `remove` selector to wipe the pairing record; falls back to `closeConnection()` if the selector is unavailable
- **`pendingDevices` set** prevents race conditions during connect/disconnect operations
- **IOReturn error handling**: `connect()` and `disconnect()` check `openConnection()` / `closeConnection()` return values; on failure the UI refreshes to reflect actual device state
- **MAC address validation**: `normalize()` validates format with regex (`^[0-9A-F]{2}(-[0-9A-F]{2}){5}$`), returns `""` for malformed input
- **`UnaddedDevice` struct** replaces named tuples for paired-but-unconfigured devices, conforming to `Identifiable`
- **Device icon resolution** maps Bluetooth device class codes + name heuristics to SF Symbols (e.g., "AirPods Max" → `headphones`, "Magic Mouse" → `magicmouse`)
- **Build timestamp**: A Run Script build phase generates `BuildTimestamp.swift` in `DERIVED_FILE_DIR` with a `buildTimestamp` constant (UTC). Runs every build (`alwaysOutOfDate = 1`)

## Project Config

- **Deployment target**: macOS 14.6
- **Swift version**: 5.0
- **Bundle ID**: `sit3.BlueSwitch`
- **Sandbox**: Enabled with Bluetooth access; no network permissions
- **Bluetooth privacy prompt** configured in `BlueSwitch/Info.plist`
