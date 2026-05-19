import Foundation

struct FireTVDevice: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var host: String
    var port: Int
    var model: String
    var supportsPairing: Bool
    var lastConnectedAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        host: String,
        port: Int = 5555,
        model: String = "Fire TV",
        supportsPairing: Bool = true,
        lastConnectedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.model = model
        self.supportsPairing = supportsPairing
        self.lastConnectedAt = lastConnectedAt
    }
}
