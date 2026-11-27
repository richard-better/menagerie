import MenagerieCore
import SwiftUI

/// Whether the machine is reachable, as a badge on its device icon. Online is
/// green, offline a dim grey, and a machine without an agent has no badge.
/// Needing a sync is shown by the Sync action, not here.
struct StatusDot: View {
  var status: MachineStatus
  var size: CGFloat = 8
  var body: some View {
    if status != .noAgent {
      Circle().fill(status.online ? Palette.green : Palette.muted)
        .opacity(status.online ? 1 : 0.5).frame(width: size, height: size)
        .overlay(Circle().stroke(Palette.background, lineWidth: 2))
        .accessibilityLabel(status.online ? "online" : "offline")
    }
  }
}
