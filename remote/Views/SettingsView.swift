import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var showingDevices = false

    var body: some View {
        Form {
            Section("Connection") {
                if let device = viewModel.selectedDevice {
                    DeviceRow(device: device)
                } else {
                    Text("No selected Fire TV")
                }

                Button("Select Fire TV") {
                    showingDevices = true
                }

                Button("Re-pair Device") {
                    if let device = viewModel.selectedDevice {
                        viewModel.connectionState = .pairingRequired(device)
                        showingDevices = true
                    }
                }

                Button("Retry Connection") {
                    Task { await viewModel.retry() }
                }
            }

            Section("Remote Feel") {
                Toggle("Button feedback", isOn: $viewModel.buttonFeedbackEnabled)
                Toggle("Haptics", isOn: $viewModel.hapticsEnabled)
                Stepper("Macro delay \(viewModel.defaultMacroDelay) ms", value: $viewModel.defaultMacroDelay, in: 0...3000, step: 100)
            }
            .onChange(of: viewModel.buttonFeedbackEnabled) { _, _ in viewModel.updateSettings() }
            .onChange(of: viewModel.hapticsEnabled) { _, _ in viewModel.updateSettings() }
            .onChange(of: viewModel.defaultMacroDelay) { _, _ in viewModel.updateSettings() }

            Section("Saved Devices") {
                ForEach(viewModel.savedDevices) { device in
                    DeviceRow(device: device)
                }
                Button(role: .destructive) {
                    viewModel.resetSavedDevices()
                } label: {
                    Text("Reset Saved Devices")
                }
            }

            Section("Privacy") {
                Text("This app only works on your local network as a Fire TV controller. It does not stream IPTV content, provide playlists, or collect IPTV content.")
                    .font(.footnote)
            }

            Section("Protocol Status") {
                Text("Network ADB control is enabled for Fire TV devices with ADB debugging turned on. Local remote protocol and companion bridge transports can still be added later.")
                    .font(.footnote)
            }
        }
        .navigationTitle("Settings")
        .sheet(isPresented: $showingDevices) {
            DeviceDiscoveryView(viewModel: viewModel)
        }
    }
}
