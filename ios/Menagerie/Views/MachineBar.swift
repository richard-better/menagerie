import FleetKit
import SwiftUI

/// The bar at the bottom of a machine's page: what it opens as icons in one
/// glass capsule, and Sync on its own at the right.
struct MachineBar: ToolbarContent {
  @Environment(FleetStore.self) private var store
  var name: String
  var status: MachineStatus
  var openDisk: () -> Void
  /// Nil until the machine has answered where it shares its screen.
  var openScreen: (() -> Void)?
  var sync: () -> Void
  var body: some ToolbarContent {
    ToolbarItemGroup(placement: .bottomBar) {
      Group {
        if store.canShowDisk(name) {
          Button("Disk", systemImage: "internaldrive", action: openDisk)
            .disabled(!status.online)
            .accessibilityLabel("Show what fills \(name)’s disk")
        }
        if store.fleet.machines[name]?.sync != nil {
          NavigationLink(value: HistoryRoute(machine: name)) {
            Label("History", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90")
          }
        }
        // Last, so that turning up late moves nothing.
        if let openScreen {
          Button("Screen", systemImage: "display", action: openScreen)
            .accessibilityLabel("Show \(name)’s screen")
        }
      }
      // Sage is for Sync alone.
      .tint(Palette.ink)
    }
    if store.can(.sync, on: name) {
      ToolbarSpacer(.flexible, placement: .bottomBar)
      ToolbarItem(placement: .bottomBar) {
        SyncButton(name: name, status: status, action: sync)
      }
    }
  }
}
