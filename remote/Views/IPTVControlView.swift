import SwiftUI

struct IPTVControlView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var showingDevices = false
    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ConnectionHeader(viewModel: viewModel, showingDevices: $showingDevices)

                HStack(spacing: 12) {
                    big(.channelDown, "CH -")
                    big(.channelUp, "CH +", style: .accent)
                }

                LazyVGrid(columns: columns, spacing: 12) {
                    iptvButton("List", "list.bullet", .customKeyCode(82))
                    iptvButton("Guide", "calendar", .customKeyCode(172))
                    iptvButton("Favorite", "star", .customKeyCode(183))
                    iptvButton("Sort", "arrow.up.arrow.down", .customKeyCode(120))
                    iptvButton("Move", "arrow.up.and.down.and.arrow.left.and.right", .customKeyCode(121))
                    iptvButton("View", "rectangle.on.rectangle", .customKeyCode(122))
                    iptvButton("Last", "arrow.uturn.backward.circle", .customKeyCode(229))
                    iptvButton("Search", "magnifyingglass", .customKeyCode(84))
                }

                NumberKeypadView { number in
                    Task { await viewModel.send(.customKeyCode(7 + number)) }
                }
            }
            .padding()
        }
        .navigationTitle("IPTV Mode")
        .remoteScreenBackground()
        .sheet(isPresented: $showingDevices) {
            DeviceDiscoveryView(viewModel: viewModel)
        }
    }

    private func big(_ command: RemoteCommand, _ title: String, style: RemoteButtonStyle = .standard) -> some View {
        RemoteButton(title: title, systemImage: command.symbolName, size: 132, style: style) {
            Task { await viewModel.send(command) }
        }
        .frame(maxWidth: .infinity)
    }

    private func iptvButton(_ title: String, _ icon: String, _ command: RemoteCommand) -> some View {
        RemoteButton(title: title, systemImage: icon, size: 96, style: .quiet) {
            Task { await viewModel.send(command) }
        }
    }
}

struct NumberKeypadView: View {
    let action: (Int) -> Void
    private let numbers = [1, 2, 3, 4, 5, 6, 7, 8, 9, 0]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        RemotePanel {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(numbers, id: \.self) { number in
                    Button {
                        action(number)
                    } label: {
                        Text("\(number)")
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Color.white.opacity(0.10))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
