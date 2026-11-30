import FleetKit
import SwiftUI

/// Sync, the primary action in sage while the machine is behind; a running job
/// shows as progress instead, and an offline machine cannot be synced.
struct SyncButton: View {
  @Environment(FleetStore.self) private var store
  var name: String
  var status: MachineStatus
  var action: () -> Void
  var body: some View {
    if store.jobs[name]?.running == true {
      ProgressView().accessibilityLabel("Syncing \(name)")
    } else if status.needsSync {
      Button("Sync", systemImage: "arrow.trianglehead.2.clockwise", action: action)
        .labelStyle(.titleAndIcon).buttonStyle(.glassProminent).tint(Palette.tint)
        .accessibilityLabel("Sync \(name)")
    } else {
      Button("Sync", systemImage: "arrow.trianglehead.2.clockwise", action: action)
        .disabled(!status.online)
        .accessibilityLabel("Sync \(name)")
    }
  }
}
