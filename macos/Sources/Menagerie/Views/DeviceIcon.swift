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
/// A machine's device icon with its status badge in the bottom-right corner.
struct DeviceIcon: View {
  var machine: Machine
  var status: MachineStatus
  var size: CGFloat
  var badge: CGFloat
  var tint: Color = Palette.ink
  var body: some View {
    Image(systemName: symbol(machine)).font(.system(size: size)).foregroundStyle(tint)
      .overlay(alignment: .bottomTrailing) {
        StatusDot(status: status, size: badge).offset(x: badge / 3, y: badge / 3)
      }
  }
}
