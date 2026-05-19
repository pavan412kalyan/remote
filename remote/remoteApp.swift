//
//  remoteApp.swift
//  remote
//
//  Created by Pavan Kalyan Reddy Thota on 5/16/26.
//

import SwiftUI

@main
struct remoteApp: App {
    @StateObject private var viewModel = AppViewModel(environment: .liveMock)

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel)
        }
    }
}
