import FleetKit
import SwiftUI

/// A machine's device icon with its status cut into the bottom-right corner.
/// With `problemsOnly`, a reachable machine is left unmarked, as in the Mac
/// app's popover.
struct DeviceIcon: View {
  var machine: Machine
  var status: MachineStatus
  var size: CGFloat
  var badge: CGFloat
  var problemsOnly = false
  var body: some View {
    Image(systemName: symbol)
      .overlay {
        if machine.device == .linuxLaptop {
          Image(systemName: "chevron.right").scaleEffect(0.45).accessibilityHidden(true)
        }
      }
      .font(.system(size: size))
      .cornerBadge(size: badge) {
        if status != .noAgent && !(problemsOnly && status.online) {
          StatusDot(status: status, size: badge)
        }
      }
      .accessibilityElement(children: .combine)
  }
  private var symbol: String {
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
}
