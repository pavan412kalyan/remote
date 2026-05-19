import Foundation

enum RemoteServiceError: LocalizedError {
    case pairingRequired
    case noConnectedDevice
    case timeout
    case transportUnavailable

    var errorDescription: String? {
        switch self {
        case .pairingRequired: "Pairing code required"
        case .noConnectedDevice: "No connected Fire TV"
        case .timeout: "The Fire TV did not respond in time"
        case .transportUnavailable: "Fire TV transport is not configured yet."
        }
    }
}

struct MockDeviceDiscoveryService: DeviceDiscoveryService {
    func discoverDevices() async throws -> [FireTVDevice] {
        try await Task.sleep(nanoseconds: 900_000_000)
        // Production placeholder: real discovery belongs in a transport adapter
        // using mDNS/SSDP, ADB pairing discovery, or a Fire TV-compatible protocol.
        return []
    }
}

actor MockFireTVConnectionService: FireTVConnectionService {
    private var currentState: ConnectionState = .idle
    private var pairedDeviceIDs: Set<UUID> = []

    var state: ConnectionState { currentState }

    func connect(to device: FireTVDevice) async throws {
        currentState = .connecting(device)
        try await Task.sleep(nanoseconds: 650_000_000)
        if device.supportsPairing && !pairedDeviceIDs.contains(device.id) {
            currentState = .pairingRequired(device)
            throw RemoteServiceError.pairingRequired
        }
        currentState = .connected(device)
    }

    func pair(device: FireTVDevice, code: String) async throws {
        currentState = .pairing(device)
        try await Task.sleep(nanoseconds: 650_000_000)
        guard code.trimmingCharacters(in: .whitespacesAndNewlines).count >= 4 else {
            currentState = .failed("Enter the pairing code shown on your TV.")
            throw RemoteServiceError.pairingRequired
        }
        pairedDeviceIDs.insert(device.id)
        currentState = .connected(device)
    }

    func disconnect() async {
        currentState = .disconnected
    }
}

struct MockRemoteCommandService: RemoteCommandService {
    func send(_ command: RemoteCommand, to device: FireTVDevice) async throws {
        // TODO: Replace with ADB or Fire TV compatible remote protocol transport.
        try await Task.sleep(nanoseconds: 80_000_000)
        throw RemoteServiceError.transportUnavailable
    }
}

struct DefaultKeyboardInputService: KeyboardInputService {
    func send(text: String, to device: FireTVDevice, commandService: RemoteCommandService) async throws {
        guard !text.isEmpty else { return }
        try await commandService.send(.inputText(text), to: device)
    }
}

struct UserDefaultsMacroService: MacroService {
    private let key = "remote.macros"

    func loadMacros() async -> [RemoteMacro] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let macros = try? JSONDecoder().decode([RemoteMacro].self, from: data) else {
            return RemoteMacro.presets
        }
        return macros
    }

    func save(_ macros: [RemoteMacro]) async {
        guard let data = try? JSONEncoder().encode(macros) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    func run(_ macro: RemoteMacro, device: FireTVDevice, commandService: RemoteCommandService) async throws {
        for action in macro.actions {
            try Task.checkCancellation()
            try await commandService.send(action.command, to: device)
            let delay = UInt64(max(0, action.delayMilliseconds)) * 1_000_000
            try await Task.sleep(nanoseconds: delay)
        }
    }
}

final class UserDefaultsStorageService: StorageService {
    private let defaults = UserDefaults.standard
    private let devicesKey = "remote.savedDevices"
    private let lastDeviceKey = "remote.lastDevice"
    private let feedbackKey = "remote.feedback"
    private let hapticsKey = "remote.haptics"
    private let macroDelayKey = "remote.defaultMacroDelay"

    func loadDevices() -> [FireTVDevice] {
        decode([FireTVDevice].self, forKey: devicesKey) ?? []
    }

    func saveDevices(_ devices: [FireTVDevice]) {
        encode(devices, forKey: devicesKey)
    }

    func loadLastDevice() -> FireTVDevice? {
        decode(FireTVDevice.self, forKey: lastDeviceKey)
    }

    func saveLastDevice(_ device: FireTVDevice?) {
        if let device {
            encode(device, forKey: lastDeviceKey)
        } else {
            defaults.removeObject(forKey: lastDeviceKey)
        }
    }

    func loadButtonFeedbackEnabled() -> Bool {
        defaults.object(forKey: feedbackKey) as? Bool ?? true
    }

    func saveButtonFeedbackEnabled(_ isEnabled: Bool) {
        defaults.set(isEnabled, forKey: feedbackKey)
    }

    func loadHapticsEnabled() -> Bool {
        defaults.object(forKey: hapticsKey) as? Bool ?? true
    }

    func saveHapticsEnabled(_ isEnabled: Bool) {
        defaults.set(isEnabled, forKey: hapticsKey)
    }

    func loadDefaultMacroDelay() -> Int {
        defaults.object(forKey: macroDelayKey) as? Int ?? 300
    }

    func saveDefaultMacroDelay(_ delay: Int) {
        defaults.set(delay, forKey: macroDelayKey)
    }

    func reset() {
        [devicesKey, lastDeviceKey, feedbackKey, hapticsKey, macroDelayKey].forEach(defaults.removeObject)
    }

    private func decode<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func encode<T: Encodable>(_ value: T, forKey key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }
}
