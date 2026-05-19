import SwiftUI
import UIKit

struct TouchpadView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var showingDevices = false

    var body: some View {
        VStack(spacing: 18) {
            ConnectionHeader(viewModel: viewModel, showingDevices: $showingDevices)

            TouchpadSurface(
                onCommand: { command in Task { await viewModel.send(command) } }
            )
            .frame(maxWidth: .infinity, minHeight: 420)
            .overlay {
                VStack(spacing: 10) {
                    Image(systemName: "hand.draw")
                        .font(.system(size: 52))
                    Text("Touchpad")
                        .font(.title2.bold())
                    Text("Swipe to navigate. Tap to select. Two-finger tap for Back.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.62))
                }
                .foregroundStyle(.white)
                .padding()
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack {
                RemoteButton(title: "Back", systemImage: "arrow.uturn.backward", size: 86) {
                    Task { await viewModel.send(.back) }
                }
                RemoteButton(title: "OK", systemImage: "circle.fill", size: 100, style: .accent) {
                    Task { await viewModel.send(.select) }
                }
                RemoteButton(title: "Menu", systemImage: "line.3.horizontal", size: 86) {
                    Task { await viewModel.send(.menu) }
                }
            }
        }
        .padding()
        .navigationTitle("Touchpad")
        .remoteScreenBackground()
        .sheet(isPresented: $showingDevices) {
            DeviceDiscoveryView(viewModel: viewModel)
        }
    }
}

struct TouchpadSurface: UIViewRepresentable {
    let onCommand: (RemoteCommand) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCommand: onCommand)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.08)
        view.isMultipleTouchEnabled = true

        let swipeUp = UISwipeGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSwipe(_:)))
        swipeUp.direction = .up
        let swipeDown = UISwipeGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSwipe(_:)))
        swipeDown.direction = .down
        let swipeLeft = UISwipeGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSwipe(_:)))
        swipeLeft.direction = .left
        let swipeRight = UISwipeGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSwipe(_:)))
        swipeRight.direction = .right

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap))
        tap.numberOfTouchesRequired = 1

        let twoFingerTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTwoFingerTap))
        twoFingerTap.numberOfTouchesRequired = 2
        tap.require(toFail: twoFingerTap)

        [swipeUp, swipeDown, swipeLeft, swipeRight, tap, twoFingerTap].forEach(view.addGestureRecognizer)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}

    final class Coordinator: NSObject {
        let onCommand: (RemoteCommand) -> Void

        init(onCommand: @escaping (RemoteCommand) -> Void) {
            self.onCommand = onCommand
        }

        @objc func handleSwipe(_ recognizer: UISwipeGestureRecognizer) {
            switch recognizer.direction {
            case .up: onCommand(.up)
            case .down: onCommand(.down)
            case .left: onCommand(.left)
            case .right: onCommand(.right)
            default: break
            }
        }

        @objc func handleTap() {
            onCommand(.select)
        }

        @objc func handleTwoFingerTap() {
            onCommand(.back)
        }
    }
}
