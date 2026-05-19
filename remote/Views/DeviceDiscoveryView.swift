import SwiftUI

struct DeviceDiscoveryView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var manualName = ""
    @State private var manualHost = ""
    @State private var manualPort = 5555

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Same Wi-Fi network required", systemImage: "wifi")
                        Label("ADB debugging or a supported Fire TV remote protocol is required for real command delivery", systemImage: "lock.shield")
                        Label("Enter the TV pairing code when Fire TV asks for it", systemImage: "number")
                    }
                    .font(.subheadline)
                }

                Section("Status") {
                    HStack {
                        Text(viewModel.connectionState.title)
                        Spacer()
                        if viewModel.isBusy { ProgressView() }
                    }
                    if let hint = viewModel.discoveryHint {
                        Text(hint)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if case .failed(let message) = viewModel.connectionState {
                        Text(message).foregroundStyle(.red)
                    }
                }

                Section("Discovered Devices") {
                    if viewModel.discoveredDevices.isEmpty {
                        ContentUnavailableView(
                            "No Devices Found",
                            systemImage: "wifi.slash",
                            description: Text("Make sure Fire TV and iPhone are on the same Wi-Fi. For Fire TV Stick, enable ADB debugging or use manual IP setup if automatic discovery is blocked by the network.")
                        )
                    }
                    ForEach(viewModel.discoveredDevices) { device in
                        Button {
                            Task { await viewModel.connect(to: device) }
                        } label: {
                            DeviceRow(device: device)
                        }
                    }
                }

                Section("Connect by IP") {
                    TextField("Device name", text: $manualName)
                        .textInputAutocapitalization(.words)
                    TextField("Fire TV IP address", text: $manualHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.numbersAndPunctuation)
                    Stepper("Port \(manualPort)", value: $manualPort, in: 1...65535)
                    Button {
                        Task {
                            await viewModel.testManualADBPort(host: manualHost, port: manualPort)
                        }
                    } label: {
                        Label("Test ADB Port", systemImage: "network")
                    }
                    Button {
                        Task {
                            await viewModel.addManualDevice(name: manualName, host: manualHost, port: manualPort)
                        }
                    } label: {
                        Label("Connect Directly", systemImage: "link")
                    }
                    Text("Use this when Search does not find the device. On Fire TV, check Settings > My Fire TV > About > Network for the IP address. Keep port 5555 for ADB.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if case .pairingRequired(let device) = viewModel.connectionState {
                    Section("Authorize \(device.name)") {
                        Text("Look at your Fire TV and approve the “Allow USB debugging?” prompt. ADB authorization usually does not use a PIN.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Button("I Approved on TV") {
                            Task { await viewModel.pair(code: "") }
                        }
                    }
                }

                Section("Saved Devices") {
                    if viewModel.savedDevices.isEmpty {
                        Text("Saved Fire TVs will appear here after a successful connection.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(viewModel.savedDevices) { device in
                            Button {
                                Task { await viewModel.connect(to: device) }
                            } label: {
                                DeviceRow(device: device)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Find Fire TV")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Search") { Task { await viewModel.discoverDevices() } }
                }
            }
            .task {
                if viewModel.discoveredDevices.isEmpty {
                    await viewModel.discoverDevices()
                }
            }
        }
    }
}

struct DeviceRow: View {
    let device: FireTVDevice

    var body: some View {
        HStack {
            Image(systemName: "tv")
                .foregroundStyle(.cyan)
            VStack(alignment: .leading) {
                Text(device.name)
                    .foregroundStyle(.primary)
                Text("\(device.model) · \(device.host):\(device.port)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
