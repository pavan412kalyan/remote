import SwiftUI

struct MainRemoteView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var showingDevices = false
    @State private var showingKeyboard = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ConnectionHeader(viewModel: viewModel, showingDevices: $showingDevices)

                HStack {
                    command(.power, title: "Power", style: .danger)
                    Spacer()
                    command(.back, title: "Back")
                    command(.home, title: "Home")
                    command(.menu, title: "Menu")
                }

                DPadView { command in
                    Task { await viewModel.send(command) }
                }

                HStack(spacing: 12) {
                    command(.rewind, title: "Rew")
                    command(.playPause, title: "Play")
                    command(.fastForward, title: "Fwd")
                }

                HStack(spacing: 12) {
                    command(.volumeDown, title: "Vol -")
                    command(.mute, title: "Mute")
                    command(.volumeUp, title: "Vol +")
                }

                HStack(spacing: 12) {
                    RemoteButton(title: "Keyboard", systemImage: "keyboard", size: 92, style: .quiet) {
                        showingKeyboard = true
                    }
                    RemoteButton(title: "Voice", systemImage: "mic", size: 92, style: .quiet) {
                        viewModel.statusMessage = "Voice control placeholder"
                    }
                }

                AppLauncherView(viewModel: viewModel)
            }
            .padding()
        }
        .navigationTitle("Fire TV Remote")
        .remoteScreenBackground()
        .sheet(isPresented: $showingDevices) {
            DeviceDiscoveryView(viewModel: viewModel)
        }
        .sheet(isPresented: $showingKeyboard) {
            KeyboardInputView(viewModel: viewModel)
        }
    }

    private func command(_ command: RemoteCommand, title: String, style: RemoteButtonStyle = .standard) -> some View {
        RemoteButton(title: title, systemImage: command.symbolName, size: 76, style: style) {
            Task { await viewModel.send(command) }
        }
    }
}

struct ConnectionHeader: View {
    @ObservedObject var viewModel: AppViewModel
    @Binding var showingDevices: Bool

    var body: some View {
        RemotePanel {
            HStack(spacing: 12) {
                Image(systemName: statusIcon)
                    .font(.title2)
                    .foregroundStyle(statusColor)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.selectedDevice?.name ?? "No Fire TV selected")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.68))
                }
                Spacer()
                Button("Devices") { showingDevices = true }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
            }
        }
    }

    private var subtitle: String {
        if let message = viewModel.statusMessage { return message }
        return viewModel.connectionState.title
    }

    private var statusIcon: String {
        if case .connected = viewModel.connectionState { return "wifi" }
        if case .searching = viewModel.connectionState { return "dot.radiowaves.left.and.right" }
        return "wifi.exclamationmark"
    }

    private var statusColor: Color {
        if case .connected = viewModel.connectionState { return .green }
        if case .failed = viewModel.connectionState { return .red }
        return .yellow
    }
}

struct DPadView: View {
    let action: (RemoteCommand) -> Void

    var body: some View {
        VStack(spacing: 8) {
            RemoteButton(title: "", systemImage: "chevron.up", size: 86, style: .quiet) { action(.up) }
            HStack(spacing: 8) {
                RemoteButton(title: "", systemImage: "chevron.left", size: 86, style: .quiet) { action(.left) }
                RemoteButton(title: "OK", systemImage: "circle.fill", size: 104, style: .accent) { action(.select) }
                RemoteButton(title: "", systemImage: "chevron.right", size: 86, style: .quiet) { action(.right) }
            }
            RemoteButton(title: "", systemImage: "chevron.down", size: 86, style: .quiet) { action(.down) }
        }
        .padding(12)
        .background(Color.black.opacity(0.28))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
