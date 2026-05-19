import SwiftUI

struct AppLauncherView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        RemotePanel {
            VStack(alignment: .leading, spacing: 12) {
                Text("IPTV Apps")
                    .font(.headline)
                    .foregroundStyle(.white)
                ForEach(viewModel.knownApps) { app in
                    Button {
                        Task { await viewModel.send(.launchApp(app.packageName)) }
                    } label: {
                        HStack {
                            Image(systemName: app.icon)
                                .frame(width: 28)
                            Text(app.name)
                            Spacer()
                            Image(systemName: "arrow.up.forward.app")
                        }
                        .foregroundStyle(.white)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
                Text("Installed app listing depends on the selected Fire TV protocol. These shortcuts use known package names and can be customized with macros.")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
    }
}
