import Foundation

struct MacroAction: Identifiable, Codable, Hashable {
    var id: UUID
    var command: RemoteCommand
    var delayMilliseconds: Int

    init(id: UUID = UUID(), command: RemoteCommand, delayMilliseconds: Int = 300) {
        self.id = id
        self.command = command
        self.delayMilliseconds = delayMilliseconds
    }
}

struct RemoteMacro: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var icon: String
    var actions: [MacroAction]

    init(id: UUID = UUID(), name: String, icon: String, actions: [MacroAction]) {
        self.id = id
        self.name = name
        self.icon = icon
        self.actions = actions
    }

    static let presets: [RemoteMacro] = [
        RemoteMacro(name: "Open IPTV", icon: "tv", actions: [
            MacroAction(command: .home),
            MacroAction(command: .launchApp("com.example.iptv"))
        ]),
        RemoteMacro(name: "Go Favorites", icon: "star", actions: [
            MacroAction(command: .menu),
            MacroAction(command: .down),
            MacroAction(command: .select)
        ]),
        RemoteMacro(name: "Open Guide", icon: "list.bullet.rectangle", actions: [
            MacroAction(command: .customKeyCode(172))
        ]),
        RemoteMacro(name: "Channel Up 5", icon: "arrow.up.circle", actions: (0..<5).map { _ in MacroAction(command: .channelUp) }),
        RemoteMacro(name: "Back Live TV", icon: "dot.radiowaves.left.and.right", actions: [
            MacroAction(command: .back),
            MacroAction(command: .select)
        ]),
        RemoteMacro(name: "Favorite Channel", icon: "heart", actions: [
            MacroAction(command: .customKeyCode(82)),
            MacroAction(command: .right),
            MacroAction(command: .select)
        ]),
        RemoteMacro(name: "Bottom Bar", icon: "rectangle.bottomthird.inset.filled", actions: [
            MacroAction(command: .down),
            MacroAction(command: .down),
            MacroAction(command: .down)
        ])
    ]
}
