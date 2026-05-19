import SwiftUI
import UIKit

@MainActor
final class AppViewModel: ObservableObject {
    @Published var discoveredDevices: [FireTVDevice] = []
    @Published var savedDevices: [FireTVDevice]
    @Published var selectedDevice: FireTVDevice?
    @Published var connectionState: ConnectionState = .idle
    @Published var macros: [RemoteMacro] = []
    @Published var knownApps: [KnownFireTVApp] = KnownFireTVApp.iptvDefaults
    @Published var buttonFeedbackEnabled: Bool
    @Published var hapticsEnabled: Bool
    @Published var defaultMacroDelay: Int
    @Published var statusMessage: String?
    @Published var discoveryHint: String?
    @Published var isBusy = false

    let environment: AppEnvironment

    init(environment: AppEnvironment) {
        self.environment = environment
        self.savedDevices = environment.storageService.loadDevices()
        self.selectedDevice = environment.storageService.loadLastDevice()
        self.buttonFeedbackEnabled = environment.storageService.loadButtonFeedbackEnabled()
        self.hapticsEnabled = environment.storageService.loadHapticsEnabled()
        self.defaultMacroDelay = environment.storageService.loadDefaultMacroDelay()
        Task {
            macros = await environment.macroService.loadMacros()
            await autoReconnect()
        }
    }

    var connectedDevice: FireTVDevice? {
        if case .connected(let device) = connectionState { return device }
        return nil
    }

    func discoverDevices() async {
        RemoteLogger.info("UI discovery requested")
        isBusy = true
        connectionState = .searching
        discoveryHint = "Scanning for Fire TV ADB on port 5555..."
        defer { isBusy = false }
        do {
            discoveredDevices = try await environment.discoveryService.discoverDevices()
            if let first = discoveredDevices.first {
                RemoteLogger.info("UI discovery found \(discoveredDevices.count) devices; first=\(first.host):\(first.port)")
                connectionState = .foundDevice(first)
                discoveryHint = "Found \(discoveredDevices.count) device\(discoveredDevices.count == 1 ? "" : "s")."
            } else {
                RemoteLogger.info("UI discovery completed with no devices")
                connectionState = .failed("No Fire TV devices were found on this Wi-Fi network.")
                discoveryHint = "Automatic discovery can be blocked by router isolation, iOS network limits, or Fire TV ADB not listening on port 5555. Use Connect by IP if you know the Fire TV address."
            }
        } catch {
            RemoteLogger.error("UI discovery failed: \(error.localizedDescription)")
            connectionState = .failed(error.localizedDescription)
            discoveryHint = error.localizedDescription
        }
    }

    func connect(to device: FireTVDevice) async {
        RemoteLogger.info("UI connect requested for \(device.host):\(device.port)")
        selectedDevice = device
        connectionState = .connecting(device)
        do {
            try await environment.connectionService.connect(to: device)
            await refreshConnectionState(fallbackDevice: device)
            saveConnectedDevice(device)
            RemoteLogger.info("UI connect completed for \(device.host):\(device.port)")
        } catch RemoteServiceError.pairingRequired {
            RemoteLogger.info("UI connect requires ADB authorization for \(device.host):\(device.port)")
            connectionState = .pairingRequired(device)
        } catch {
            RemoteLogger.error("UI connect failed for \(device.host):\(device.port): \(error.localizedDescription)")
            connectionState = .failed(error.localizedDescription)
        }
    }

    func addManualDevice(name: String, host: String, port: Int) async {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedHost.isEmpty else {
            connectionState = .failed("Enter the Fire TV IP address.")
            return
        }

        let device = FireTVDevice(
            name: cleanedName.isEmpty ? "Fire TV" : cleanedName,
            host: cleanedHost,
            port: port,
            model: port == 5555 ? "ADB-enabled Fire TV" : "Fire TV",
            supportsPairing: false
        )
        await connect(to: device)
    }

    func testManualADBPort(host: String, port: Int) async {
        let cleanedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedHost.isEmpty else {
            discoveryHint = "Enter the Fire TV IP address first."
            return
        }

        isBusy = true
        discoveryHint = "Testing \(cleanedHost):\(port)..."
        defer { isBusy = false }

        let isReachable = await environment.adbPortTestService.testADBPort(host: cleanedHost, port: port)
        if isReachable {
            RemoteLogger.info("Manual ADB port test succeeded for \(cleanedHost):\(port)")
            discoveryHint = "Port \(port) is reachable. Tap Connect Directly and approve the ADB prompt on the TV."
        } else {
            RemoteLogger.error("Manual ADB port test failed for \(cleanedHost):\(port)")
            discoveryHint = "Cannot reach \(cleanedHost):\(port). Fire TV ADB is off, the IP is wrong, or the Wi-Fi/router blocks device-to-device TCP."
        }
    }

    func pair(code: String) async {
        guard let selectedDevice else { return }
        do {
            try await environment.connectionService.pair(device: selectedDevice, code: code)
            await refreshConnectionState(fallbackDevice: selectedDevice)
            saveConnectedDevice(selectedDevice)
        } catch {
            await refreshConnectionState(fallbackDevice: selectedDevice)
        }
    }

    func disconnect() async {
        await environment.connectionService.disconnect()
        connectionState = .disconnected
    }

    func retry() async {
        guard let device = selectedDevice ?? savedDevices.first else {
            await discoverDevices()
            return
        }
        await connect(to: device)
    }

    func send(_ command: RemoteCommand) async {
        guard let device = connectedDevice ?? selectedDevice else {
            statusMessage = "Connect to a Fire TV first."
            return
        }
        RemoteLogger.info("UI send command \(command.label) to \(device.host):\(device.port)")
        feedback()
        do {
            try await environment.commandService.send(command, to: device)
            statusMessage = command.label
            RemoteLogger.info("UI command \(command.label) completed")
        } catch {
            statusMessage = error.localizedDescription
            RemoteLogger.error("UI command \(command.label) failed: \(error.localizedDescription)")
        }
    }

    func sendText(_ text: String) async {
        guard let device = connectedDevice ?? selectedDevice else { return }
        do {
            try await environment.keyboardService.send(text: text, to: device, commandService: environment.commandService)
            statusMessage = "Text sent"
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func runMacro(_ macro: RemoteMacro) async {
        guard let device = connectedDevice ?? selectedDevice else { return }
        do {
            try await environment.macroService.run(macro, device: device, commandService: environment.commandService)
            statusMessage = "Ran \(macro.name)"
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func saveMacro(_ macro: RemoteMacro) async {
        if let index = macros.firstIndex(where: { $0.id == macro.id }) {
            macros[index] = macro
        } else {
            macros.append(macro)
        }
        await environment.macroService.save(macros)
    }

    func deleteMacro(at offsets: IndexSet) {
        macros.remove(atOffsets: offsets)
        Task { await environment.macroService.save(macros) }
    }

    func updateSettings() {
        environment.storageService.saveButtonFeedbackEnabled(buttonFeedbackEnabled)
        environment.storageService.saveHapticsEnabled(hapticsEnabled)
        environment.storageService.saveDefaultMacroDelay(defaultMacroDelay)
    }

    func resetSavedDevices() {
        environment.storageService.reset()
        savedDevices = []
        selectedDevice = nil
        connectionState = .idle
    }

    private func autoReconnect() async {
        guard let selectedDevice else { return }
        await connect(to: selectedDevice)
    }

    private func refreshConnectionState(fallbackDevice: FireTVDevice) async {
        let state = await environment.connectionService.state
        if case .idle = state {
            connectionState = .connected(fallbackDevice)
        } else {
            connectionState = state
        }
    }

    private func saveConnectedDevice(_ device: FireTVDevice) {
        var updated = device
        updated.lastConnectedAt = Date()
        selectedDevice = updated
        if let index = savedDevices.firstIndex(where: { $0.host == updated.host }) {
            savedDevices[index] = updated
        } else {
            savedDevices.append(updated)
        }
        environment.storageService.saveDevices(savedDevices)
        environment.storageService.saveLastDevice(updated)
    }

    private func feedback() {
        guard hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

struct KnownFireTVApp: Identifiable, Hashable {
    let id: String
    let name: String
    let packageName: String
    let icon: String

    static let iptvDefaults = [
        KnownFireTVApp(id: "tivimate", name: "TiviMate", packageName: "ar.tvplayer.tv", icon: "play.tv"),
        KnownFireTVApp(id: "iptvsmarters", name: "IPTV Smarters", packageName: "com.nst.iptvsmarterstvbox", icon: "rectangle.stack"),
        KnownFireTVApp(id: "xciptv", name: "XCIPTV", packageName: "com.nathnetwork.xciptv", icon: "sparkles"),
        KnownFireTVApp(id: "kodi", name: "Kodi", packageName: "org.xbmc.kodi", icon: "diamond")
    ]
}
