import SwiftUI

struct AboutView: View {
    var body: some View {
        VStack(spacing: 12) {
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 96, height: 96)
            }

            Text("BlueSwitch")
                .font(.title)
                .fontWeight(.bold)

            if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
               let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
                Text("Version \(version) (\(build))")
                    .foregroundStyle(.secondary)
            }

            Text("Built \(buildTimestamp)")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(width: 300, height: 260)
    }
}
