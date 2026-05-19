import Foundation

protocol DeviceDiscoveryService {
    func discoverDevices() async throws -> [FireTVDevice]
}

protocol FireTVConnectionService: AnyObject {
    var state: ConnectionState { get async }
    func connect(to device: FireTVDevice) async throws
    func pair(device: FireTVDevice, code: String) async throws
    func disconnect() async
}

protocol RemoteCommandService {
    func send(_ command: RemoteCommand, to device: FireTVDevice) async throws
}

protocol ADBPortTestService {
    func testADBPort(host: String, port: Int) async -> Bool
}

protocol MacroService {
    func loadMacros() async -> [RemoteMacro]
    func save(_ macros: [RemoteMacro]) async
    func run(_ macro: RemoteMacro, device: FireTVDevice, commandService: RemoteCommandService) async throws
}

protocol KeyboardInputService {
    func send(text: String, to device: FireTVDevice, commandService: RemoteCommandService) async throws
}

protocol StorageService {
    func loadDevices() -> [FireTVDevice]
    func saveDevices(_ devices: [FireTVDevice])
    func loadLastDevice() -> FireTVDevice?
    func saveLastDevice(_ device: FireTVDevice?)
    func loadButtonFeedbackEnabled() -> Bool
    func saveButtonFeedbackEnabled(_ isEnabled: Bool)
    func loadHapticsEnabled() -> Bool
    func saveHapticsEnabled(_ isEnabled: Bool)
    func loadDefaultMacroDelay() -> Int
    func saveDefaultMacroDelay(_ delay: Int)
    func reset()
}

struct AppEnvironment {
    let discoveryService: DeviceDiscoveryService
    let connectionService: FireTVConnectionService
    let commandService: RemoteCommandService
    let adbPortTestService: ADBPortTestService
    let macroService: MacroService
    let keyboardService: KeyboardInputService
    let storageService: StorageService

    static var liveMock: AppEnvironment {
        let storage = UserDefaultsStorageService()
        return AppEnvironment(
            discoveryService: LocalNetworkDiscoveryService(),
            connectionService: ADBConnectionService(),
            commandService: ADBRemoteCommandService(),
            adbPortTestService: LocalADBPortTestService(),
            macroService: UserDefaultsMacroService(),
            keyboardService: DefaultKeyboardInputService(),
            storageService: storage
        )
    }
}
