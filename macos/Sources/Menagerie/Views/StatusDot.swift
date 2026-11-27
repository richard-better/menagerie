import MenagerieCore
import SwiftUI

/// Whether the machine is reachable, as a badge on its device icon. Online is a
/// filled green dot, offline a hollow ring, so the two differ in shape as well as
/// colour; a machine without an agent has no badge. Needing a sync is shown by the
/// Sync action, not here.
struct StatusDot: View {
  var status: MachineStatus
  var size: CGFloat = 8
  var body: some View {
    if status != .noAgent {
      Group {
        if status.online {
          Circle().fill(Palette.green)
        } else {
          Circle().strokeBorder(Palette.muted, lineWidth: max(1.5, size / 4))
        }
      }
      .frame(width: size, height: size)
      .accessibilityLabel(status.online ? "Online" : "Offline")
    }
  }
}
