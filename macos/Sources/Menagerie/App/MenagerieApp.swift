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
    .defaultSize(width: 820, height: 760)
    .defaultLaunchBehavior(
      ProcessInfo.processInfo.arguments.contains("--show-window") ? .presented : .suppressed
    )
    .commands { MachineCommands(model: model) }
    Settings { SettingsView(model: model) }
  }
}
