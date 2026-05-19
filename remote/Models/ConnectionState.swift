import Foundation

enum ConnectionState: Equatable {
    case idle
    case searching
    case foundDevice(FireTVDevice)
    case pairingRequired(FireTVDevice)
    case pairing(FireTVDevice)
    case connecting(FireTVDevice)
    case connected(FireTVDevice)
    case disconnected
    case failed(String)

    var title: String {
        switch self {
        case .idle: "Ready"
        case .searching: "Searching"
        case .foundDevice: "Found device"
        case .pairingRequired: "Pairing required"
        case .pairing: "Pairing"
        case .connecting: "Connecting"
        case .connected: "Connected"
        case .disconnected: "Disconnected"
        case .failed: "Connection failed"
        }
    }
}
