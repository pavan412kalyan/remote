import SwiftUI

struct RemoteButton: View {
    let title: String
    let systemImage: String
    var size: CGFloat = 64
    var style: RemoteButtonStyle = .standard
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: size > 70 ? 26 : 21, weight: .semibold))
                if !title.isEmpty {
                    Text(title)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
            }
            .foregroundStyle(style.foreground)
            .frame(width: size, height: size)
            .background(style.background)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title.isEmpty ? systemImage : title)
    }
}

enum RemoteButtonStyle {
    case standard
    case accent
    case danger
    case quiet

    var background: Color {
        switch self {
        case .standard: Color.white.opacity(0.12)
        case .accent: Color.cyan.opacity(0.82)
        case .danger: Color.red.opacity(0.72)
        case .quiet: Color.white.opacity(0.07)
        }
    }

    var foreground: Color {
        switch self {
        case .accent: Color.black
        default: Color.white
        }
    }
}

struct RemotePanel<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(14)
            .background(Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

extension View {
    func remoteScreenBackground() -> some View {
        background(
            LinearGradient(
                colors: [Color(red: 0.04, green: 0.05, blue: 0.07), Color(red: 0.09, green: 0.11, blue: 0.13)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
        )
    }
}
