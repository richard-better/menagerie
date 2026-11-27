import MenagerieCore
import SwiftUI

/// One machine in the sidebar: its device with the online badge, its name, and
/// the drift label on the right when it needs a sync. In sync and online need no
/// words; the role is a tooltip.
struct MachineSidebarRow: View {
  var name: String
  var machine: Machine
  var status: MachineStatus
  var job: Job?
  /// The selected row's highlight takes the system accent; status colours would
  /// clash with it, so that row uses plain styles.
  var selected: Bool
  var body: some View {
    HStack(spacing: 10) {
      DeviceIcon(
        machine: machine, status: status, size: 16, badge: 7,
        tint: selected ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.ink)
      )
      .frame(width: 24)
      Text(name).lineLimit(1).truncationMode(.middle)
      Spacer(minLength: 4)
      if job?.running == true {
        ProgressView().controlSize(.mini)
      } else if status.needsSync {
        Text(status.label).monospacedDigit()
          .foregroundStyle(selected ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.amber))
      }
    }
    .help(machine.role ?? "")
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(machineAccessibilityLabel(name, status: status))
  }
}
