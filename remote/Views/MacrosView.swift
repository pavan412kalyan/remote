import SwiftUI

struct MacrosView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var editingMacro: RemoteMacro?
    @State private var creatingMacro = false

    var body: some View {
        List {
            Section("Saved Command Sequences") {
                ForEach(viewModel.macros) { macro in
                    Button {
                        Task { await viewModel.runMacro(macro) }
                    } label: {
                        HStack {
                            Image(systemName: macro.icon)
                                .foregroundStyle(.cyan)
                                .frame(width: 30)
                            VStack(alignment: .leading) {
                                Text(macro.name)
                                Text("\(macro.actions.count) commands")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                editingMacro = macro
                            } label: {
                                Image(systemName: "slider.horizontal.3")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
                .onDelete(perform: viewModel.deleteMacro)
            }
        }
        .navigationTitle("Macros")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    creatingMacro = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $editingMacro) { macro in
            MacroEditorView(viewModel: viewModel, macro: macro)
        }
        .sheet(isPresented: $creatingMacro) {
            MacroEditorView(
                viewModel: viewModel,
                macro: RemoteMacro(
                    name: "New Macro",
                    icon: "bolt.horizontal",
                    actions: [MacroAction(command: .home, delayMilliseconds: viewModel.defaultMacroDelay)]
                )
            )
        }
    }
}

struct MacroEditorView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State var macro: RemoteMacro
    @State private var selectedCommand: CommandTemplate = .home

    var body: some View {
        NavigationStack {
            Form {
                Section("Details") {
                    TextField("Name", text: $macro.name)
                    TextField("SF Symbol icon", text: $macro.icon)
                }

                Section("Add Command") {
                    Picker("Command", selection: $selectedCommand) {
                        ForEach(CommandTemplate.allCases) { template in
                            Label(template.title, systemImage: template.command.symbolName)
                                .tag(template)
                        }
                    }
                    Stepper("Delay \(viewModel.defaultMacroDelay) ms", value: $viewModel.defaultMacroDelay, in: 0...3000, step: 100)
                    Button("Add") {
                        macro.actions.append(MacroAction(command: selectedCommand.command, delayMilliseconds: viewModel.defaultMacroDelay))
                    }
                }

                Section("Sequence") {
                    ForEach($macro.actions) { $action in
                        HStack {
                            Image(systemName: action.command.symbolName)
                            Text(action.command.label)
                            Spacer()
                            Text("\(action.delayMilliseconds) ms")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { macro.actions.remove(atOffsets: $0) }
                    .onMove { macro.actions.move(fromOffsets: $0, toOffset: $1) }
                }
            }
            .navigationTitle("Macro")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        Task {
                            viewModel.updateSettings()
                            await viewModel.saveMacro(macro)
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .bottomBar) {
                    EditButton()
                }
            }
        }
    }
}

enum CommandTemplate: String, CaseIterable, Identifiable {
    case home
    case back
    case menu
    case up
    case down
    case left
    case right
    case select
    case channelUp
    case channelDown
    case guide
    case search
    case favorite

    var id: String { rawValue }

    var title: String { command.label }

    var command: RemoteCommand {
        switch self {
        case .home: .home
        case .back: .back
        case .menu: .menu
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .select: .select
        case .channelUp: .channelUp
        case .channelDown: .channelDown
        case .guide: .customKeyCode(172)
        case .search: .customKeyCode(84)
        case .favorite: .customKeyCode(183)
        }
    }
}
