import AppKit
import MenagerieCore
import SwiftUI

@main struct MenagerieApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
  var body: some Scene {
    let model = delegate.model
    Window("Menagerie", id: FleetWindow.id) {
      FleetView(model: model).task { model.start() }
        .onDisappear {
          model.closeWindow()
          ServiceIcon.releaseImages()
        }
        .background(
          WindowLifetime(
            live: model.observations[model.selected]?.report != nil,
            sequence: WindowTiming.shared.sequence))
    }
    // The column and the panel draw their own top, with the controls in the
    // panel's header; a toolbar would take the clicks meant for them.
    .windowStyle(.hiddenTitleBar)
    .defaultSize(width: 1000, height: 720)
    .defaultLaunchBehavior(
      ProcessInfo.processInfo.arguments.contains("--show-window") ? .presented : .suppressed
    )
    .commands {
      MachineCommands(model: model)
      TerminalCommands()
    }
    WindowGroup("Terminal", id: TerminalWindow.id, for: String.self) { $name in
      if let name { TerminalWindow(model: model, name: name) }
    }
    .defaultSize(width: 760, height: 480)
    .defaultLaunchBehavior(.suppressed)
    .restorationBehavior(.disabled)
    Settings { SettingsView(model: model) }
  }
}
