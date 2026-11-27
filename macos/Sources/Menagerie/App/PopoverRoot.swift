import AppKit
import SwiftUI

struct PopoverRoot: View {
  var model: Model
  var dismiss: () -> Void
  var register: (@escaping () -> Void) -> Void
  @Environment(\.openWindow) var openWindow
  var body: some View {
    FleetPopover(model: model, open: openFleet)
      .onAppear { register(openFleet) }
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
    if let window = NSApp.windows.first(where: { $0.title == "Menagerie" && $0.canBecomeMain }) {
      window.makeKeyAndOrderFront(nil)
      DispatchQueue.main.async {
        WindowTiming.shared.display(window, live: model.observations[model.selected]?.report != nil)
      }
    } else {
      openWindow(id: "fleet")
    }
    NSApp.activate()
  }
}
