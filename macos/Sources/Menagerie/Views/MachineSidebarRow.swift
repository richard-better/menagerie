import MenagerieCore
import SwiftUI

/// One machine in the sidebar: its device and status badge, its name, and one
/// line saying what needs attention, or its role when nothing does.
struct MachineSidebarRow: View {
  var name: String
  var machine: Machine
  var status: MachineStatus
  var job: Job?
  /// The selected row's highlight takes the system accent; status colours would
  /// clash with it, so that row uses plain primary and secondary styles.
  var selected: Bool
  var body: some View {
    HStack(spacing: 10) {
      DeviceIcon(
        machine: machine, status: status, size: 18, badge: 7,
        tint: selected ? .primary : Palette.ink
      )
      .frame(width: 28)
      VStack(alignment: .leading, spacing: 1) {
        Text(name).lineLimit(1).truncationMode(.middle)
        detail.font(.subheadline).lineLimit(1)
      }
    }
    .padding(.vertical, 3)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(machineAccessibilityLabel(name, status: status))
  }
  @ViewBuilder private var detail: some View {
    if job?.running == true {
      Text("Syncing…").foregroundStyle(secondary)
    } else if let drift = driftDescription(status) {
      Text(drift).foregroundStyle(
        selected ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.amber))
    } else if status == .offline {
      Text("Offline").foregroundStyle(secondary)
    } else {
      Text(machine.role ?? (status == .noAgent ? "No agent" : "In sync"))
        .foregroundStyle(secondary)
    }
  }
  private var secondary: AnyShapeStyle {
    selected ? AnyShapeStyle(.secondary) : AnyShapeStyle(Palette.muted)
  }
}
