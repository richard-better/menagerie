import SwiftUI

/// The menu bar while a window is open: the Machine menu, fleet file access, and
/// keyboard paths for everything the fleet window offers.
struct MachineCommands: Commands {
  @Bindable var model: Model
  @Environment(\.openWindow) private var openWindow
  var body: some Commands {
    CommandGroup(replacing: .newItem) {}
    CommandGroup(after: .appSettings) {
      Button("Edit Fleet File…", action: model.editFleet)
      Button("Pair iPhone…") {
        openWindow(id: FleetWindow.id)
        model.isPairing = true
      }
      .disabled(!model.canPair)
    }
    CommandMenu("Machine") {
      Button("Refresh", action: model.refresh).keyboardShortcut("r")
      Divider()
      Button("Sync", action: model.syncSelected)
        .keyboardShortcut("s", modifiers: [.command, .shift])
        .disabled(!model.canDeploySelected)
      Divider()
      Button("Open Terminal", action: openTerminal).keyboardShortcut("t")
        .disabled(!model.canOpenTerminal)
      Button("Open Terminal in New Window", action: openTerminalWindow)
        .keyboardShortcut("t", modifiers: [.command, .option])
        .disabled(!model.canOpenTerminal)
      Button("Show Screen", action: model.showScreen)
        .disabled(model.screenAddress == nil || model.focus == .screen)
      Button("Flake Updates") { model.focus = .inputs }
        .keyboardShortcut("u", modifiers: [.command, .shift])
        .disabled(model.fleet?.repoPath == nil || model.focus == .inputs)
      #if MENAGERIE_MESH
        Button("Show Mesh") { model.focus = .mesh }
          .disabled(model.fleet?.order.isEmpty != false || model.focus == .mesh)
      #endif
      Button("Show History") { model.focus = .history }
        .keyboardShortcut("y")
        .disabled(model.focus == .history)
      Button("Show Disk Usage", action: model.showDisk)
        .keyboardShortcut("d", modifiers: [.command, .shift])
        .disabled(model.focus == .disk || !model.canShowDisk)
      Button("Explore Nix") { model.explore() }.disabled(!model.canPreviewSync)
      Button("Inspect Nix Store") { model.explore(.store) }
        .disabled(model.nixProfile == nil)
      Button("Preview Sync") { model.explore(.preview) }.disabled(!model.canPreviewSync)
      Button("Back", action: model.goBack)
        .keyboardShortcut("[")
        .disabled(model.focus == nil)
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
  /// The terminal in focus, or its own window when it already has one.
  private func openTerminal() {
    let id = TerminalID(model.selected)
    if model.detachedTerminals.contains(id) {
      openWindow(id: TerminalWindow.id, value: id)
    } else if model.canOpenTerminal {
      model.terminalUser = nil
      model.focus = .terminal
    }
  }
  private func openTerminalWindow() {
    let name = model.focus == .terminal ? model.terminalID : TerminalID(model.selected)
    // Out of the panel first: the shell's view lives in one window at a time.
    if model.focus == .terminal { model.focus = nil }
    Task { @MainActor in openWindow(id: TerminalWindow.id, value: name) }
  }
}
