//
//  BlueSwitchApp.swift
//  BlueSwitch
//
//  Created by Krzysztof Wolniak on 14/03/2026.
//

import SwiftUI

@main
struct BlueSwitchApp: App {
    @State private var manager = BluetoothManager()

    var body: some Scene {
        MenuBarExtra("BlueSwitch", systemImage: "keyboard") {
            DeviceMenuView(manager: manager)
        }
    }
}
