import MenagerieCore
import SwiftUI

func symbol(_ machine: Machine) -> String {
  switch machine.device {
  case .laptop: "laptopcomputer"
  case .desktop: "desktopcomputer"
  case .server: "server.rack"
  case .box: "externaldrive"
  case .phone: "iphone"
  case .other: "display"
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
    Image(systemName: symbol(machine)).font(.system(size: size)).foregroundStyle(tint)
      .cornerBadge(size: badge) {
        if status != .noAgent && !(problemsOnly && status.online) {
          StatusDot(status: status, size: badge)
        }
      }
      .accessibilityElement(children: .combine)
  }
}
