import Foundation

protocol FireTVTransport {
    func discover() async throws -> [FireTVDevice]
    func connect(to device: FireTVDevice) async throws
    func pair(device: FireTVDevice, code: String) async throws
    func send(_ command: RemoteCommand, to device: FireTVDevice) async throws
    func disconnect() async
}

struct ADBTransport: FireTVTransport {
    func discover() async throws -> [FireTVDevice] {
        // TODO: Discover ADB-enabled Fire TV devices via mDNS or user-entered IP.
        []
    }

    func connect(to device: FireTVDevice) async throws {
        // TODO: Open network ADB connection and complete authentication.
    }

    func pair(device: FireTVDevice, code: String) async throws {
        // TODO: Implement ADB pairing flow for Fire OS versions that require pairing.
    }

    func send(_ command: RemoteCommand, to device: FireTVDevice) async throws {
        // TODO: Map RemoteCommand to Android keyevents, text input, and app launch shell commands.
    }

    func disconnect() async {}
}

struct LocalRemoteProtocolTransport: FireTVTransport {
    func discover() async throws -> [FireTVDevice] {
        // TODO: Discover devices exposing a Fire TV-compatible local remote protocol.
        []
    }

    func connect(to device: FireTVDevice) async throws {
        // TODO: Establish local protocol session.
    }

    func pair(device: FireTVDevice, code: String) async throws {
        // TODO: Exchange pairing credentials with the TV.
    }

    func send(_ command: RemoteCommand, to device: FireTVDevice) async throws {
        // TODO: Encode and send command frames for the selected remote protocol.
    }

    func disconnect() async {}
}

struct CompanionBridgeTransport: FireTVTransport {
    func discover() async throws -> [FireTVDevice] {
        // TODO: Discover or fetch companion bridge targets.
        []
    }

    func connect(to device: FireTVDevice) async throws {
        // TODO: Connect to a future local/cloud companion bridge.
    }

    func pair(device: FireTVDevice, code: String) async throws {
        // TODO: Forward pairing through companion bridge.
    }

    func send(_ command: RemoteCommand, to device: FireTVDevice) async throws {
        // TODO: Forward commands through companion bridge.
    }

    func disconnect() async {}
}
