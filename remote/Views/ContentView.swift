import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        TabView {
            NavigationStack {
                MainRemoteView(viewModel: viewModel)
            }
            .tabItem { Label("Remote", systemImage: "av.remote") }

            NavigationStack {
                IPTVControlView(viewModel: viewModel)
            }
            .tabItem { Label("IPTV", systemImage: "play.tv") }

            NavigationStack {
                TouchpadView(viewModel: viewModel)
            }
            .tabItem { Label("Touch", systemImage: "rectangle.and.hand.point.up.left") }

            NavigationStack {
                MacrosView(viewModel: viewModel)
            }
            .tabItem { Label("Macros", systemImage: "bolt.horizontal") }

            NavigationStack {
                SettingsView(viewModel: viewModel)
            }
            .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(.cyan)
        .preferredColorScheme(.dark)
    }
}

#Preview {
    ContentView(viewModel: AppViewModel(environment: .liveMock))
}
