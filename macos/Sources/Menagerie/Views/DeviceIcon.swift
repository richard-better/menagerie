import MenagerieCore
import SwiftUI

private func symbol(_ machine: Machine) -> String {
  switch machine.device {
  case .raspberryPi: "cpu"
  case .laptop, .linuxLaptop: "laptopcomputer"
  case .desktop: "desktopcomputer"
  case .server: "server.rack"
  case .box: "externaldrive"
  case .phone: "iphone"
  case .other: "display"
  }
}
func deviceGlyph(_ machine: Machine) -> some View {
  Image(systemName: symbol(machine))
    .overlay {
      if machine.device == .linuxLaptop {
        Image(systemName: "chevron.right")
          .scaleEffect(0.45)
          .accessibilityHidden(true)
      }
    }
}

/// A machine's device icon with its status badge in the bottom-right corner. The
/// badge is cut out of the icon, so it reads on any surface.
struct DeviceIcon: View {
  var machine: Machine
  var status: MachineStatus
  var size: CGFloat
  var badge: CGFloat
  var tint: AnyShapeStyle = AnyShapeStyle(Palette.ink)
  /// Leaves a reachable machine unbadged, so only an offline one is marked.
  var problemsOnly = false
  var body: some View {
    deviceGlyph(machine).font(.system(size: size)).foregroundStyle(tint)
      .cornerBadge(size: badge) {
        if status != .noAgent && !(problemsOnly && status.online) {
          StatusDot(status: status, size: badge)
        }
      }
      .accessibilityElement(children: .combine)
  }
}
