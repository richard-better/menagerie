import AppKit
import SwiftUI

struct PopoverRoot: View {
  var model: Model
  var dismiss: () -> Void
  var chooseExit: (String) -> Void
  var register: (SceneActions) -> Void
  @Environment(\.openWindow) private var openWindow
  @Environment(\.openSettings) private var openSettings
  var body: some View {
    FleetPopover(model: model, open: openFleet, chooseExit: chooseExit)
      .onAppear { register(SceneActions(openFleet: openFleet, openSettings: showSettings)) }
      #if MENAGERIE_BENCHMARK
        .onReceive(NotificationCenter.default.publisher(for: .init("MenagerieBenchmarkOpen"))) {
          _ in
          openFleet()
        }
      #endif
  }
  private func openFleet() {
    WindowTiming.shared.begin()
    dismiss()
    if let window = FleetWindow.current {
      window.makeKeyAndOrderFront(nil)
      DispatchQueue.main.async {
        WindowTiming.shared.display(window, live: model.observations[model.selected]?.report != nil)
      }
    } else {
      openWindow(id: FleetWindow.id)
    }
    NSApp.activate()
  }
  private func showSettings() {
    dismiss()
    openSettings()
    NSApp.activate()
  }
}
