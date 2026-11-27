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
  var body: some View {
    let offset = badge / 3
    Image(systemName: symbol(machine)).font(.system(size: size)).foregroundStyle(tint)
      .overlay(alignment: .bottomTrailing) {
        if status != .noAgent {
          Circle().frame(width: badge + 4, height: badge + 4)
            .offset(x: offset + 2, y: offset + 2).blendMode(.destinationOut)
        }
      }
      .compositingGroup()
      .overlay(alignment: .bottomTrailing) {
        StatusDot(status: status, size: badge).offset(x: offset, y: offset)
      }
      .accessibilityElement(children: .combine)
  }
}
