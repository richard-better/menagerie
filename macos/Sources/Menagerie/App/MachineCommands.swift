import SwiftUI

/// The menu bar while a window is open: the Machine menu, fleet file access, and
/// keyboard paths for everything the fleet window offers.
struct MachineCommands: Commands {
  @Bindable var model: Model
  var body: some Commands {
    CommandGroup(replacing: .newItem) {}
    CommandGroup(after: .appSettings) {
      Button("Edit Fleet File…", action: model.editFleet)
    }
    CommandMenu("Machine") {
      Button("Refresh", action: model.refresh).keyboardShortcut("r")
      Divider()
      Button("Sync", action: model.syncSelected)
        .keyboardShortcut("s", modifiers: [.command, .shift])
        .disabled(!model.canDeploySelected)
      Button("Roll Back…") { model.requestRollback(model.selected) }
        .disabled(!model.canDeploySelected)
      Divider()
      Button("Open Terminal", action: model.openTerminal).keyboardShortcut("t")
        .disabled(!model.canOpenTerminal)
      Button("Show Log") { model.page = "log" }.keyboardShortcut(
        "l", modifiers: [.command, .option])
      Button("Show Missing Changes") { model.page = "changes" }
        .keyboardShortcut("c", modifiers: [.command, .option])
      Button("Commit Checkout Changes…", action: model.loadChanges)
        .disabled(model.fleet?.repoPath == nil)
      Divider()
      Button("Previous Machine") { model.select(offset: -1) }
        .keyboardShortcut("[", modifiers: [.command, .shift])
      Button("Next Machine") { model.select(offset: 1) }
        .keyboardShortcut("]", modifiers: [.command, .shift])
      Divider()
      Picker("Machine", selection: $model.selected) {
        ForEach((model.fleet?.order ?? []).enumerated(), id: \.element) { index, name in
          if index < 9 {
            Text(name).tag(name).keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
          } else {
            Text(name).tag(name)
          }
        }
      }.pickerStyle(.inline).labelsHidden()
    }
  }
}
