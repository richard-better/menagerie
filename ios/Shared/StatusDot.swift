import FleetKit
import SwiftUI

/// Whether the machine is reachable, as a badge on its device icon: online is a
/// filled green dot, offline a hollow ring, so the two differ in shape as well
/// as colour.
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
