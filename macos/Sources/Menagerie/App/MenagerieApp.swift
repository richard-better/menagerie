import AppKit
import MenagerieCore
import SwiftUI

@main struct MenagerieApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
  var body: some Scene {
    let model = delegate.model
    Window("Menagerie", id: FleetWindow.id) {
      FleetView(model: model).task { model.start() }
        .onAppear { FleetWindow.wasOpened = true }
        .onDisappear {
          model.closeWindow()
          ServiceIcon.releaseImages()
        }
        .background(
          WindowLifetime(
            live: model.observations[model.selected]?.report != nil,
            sequence: WindowTiming.shared.sequence))
    }
    // Wide enough for a 120-column terminal, which opens in this window.
    .defaultSize(width: 940, height: 560)
    // A mark in the menu bar alone would not say where to start, the first time.
    .defaultLaunchBehavior(
      ProcessInfo.processInfo.arguments.contains("--show-window")
        || !FleetWindow.wasOpened && !FileManager.default.fileExists(atPath: model.fleetPath)
        ? .presented : .suppressed
    )
    .commands {
      MachineCommands(model: model)
      TerminalCommands()
    }
    WindowGroup("Terminal", id: TerminalWindow.id, for: TerminalID.self) { $name in
      if let name { TerminalWindow(model: model, target: name) }
    }
    .defaultSize(width: 760, height: 480)
    .defaultLaunchBehavior(.suppressed)
    .restorationBehavior(.disabled)
    Settings { SettingsView(model: model) }
  }
}
