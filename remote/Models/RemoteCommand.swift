import Foundation

enum RemoteCommand: Codable, Hashable, Identifiable {
    case up
    case down
    case left
    case right
    case select
    case back
    case home
    case menu
    case playPause
    case rewind
    case fastForward
    case volumeUp
    case volumeDown
    case mute
    case channelUp
    case channelDown
    case inputText(String)
    case launchApp(String)
    case power
    case customKeyCode(Int)

    var id: String { label + payloadDescription }

    var label: String {
        switch self {
        case .up: "Up"
        case .down: "Down"
        case .left: "Left"
        case .right: "Right"
        case .select: "Select"
        case .back: "Back"
        case .home: "Home"
        case .menu: "Menu"
        case .playPause: "Play/Pause"
        case .rewind: "Rewind"
        case .fastForward: "Fast Forward"
        case .volumeUp: "Volume Up"
        case .volumeDown: "Volume Down"
        case .mute: "Mute"
        case .channelUp: "Channel Up"
        case .channelDown: "Channel Down"
        case .inputText: "Input Text"
        case .launchApp: "Launch App"
        case .power: "Power"
        case .customKeyCode: "Custom Key"
        }
    }

    var symbolName: String {
        switch self {
        case .up: "chevron.up"
        case .down: "chevron.down"
        case .left: "chevron.left"
        case .right: "chevron.right"
        case .select: "circle"
        case .back: "arrow.uturn.backward"
        case .home: "house"
        case .menu: "line.3.horizontal"
        case .playPause: "playpause"
        case .rewind: "backward"
        case .fastForward: "forward"
        case .volumeUp: "speaker.wave.3"
        case .volumeDown: "speaker.wave.1"
        case .mute: "speaker.slash"
        case .channelUp: "chevron.up.2"
        case .channelDown: "chevron.down.2"
        case .inputText: "keyboard"
        case .launchApp: "app"
        case .power: "power"
        case .customKeyCode: "command"
        }
    }

    private var payloadDescription: String {
        switch self {
        case .inputText(let text): text
        case .launchApp(let package): package
        case .customKeyCode(let code): "\(code)"
        default: ""
        }
    }
}
