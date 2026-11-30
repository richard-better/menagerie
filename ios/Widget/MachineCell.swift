import FleetKit
import SwiftUI

/// A machine in the widget: its icon, badged only when offline, its name and
/// drift, and, when there is room, the tiles of services that are down.
struct MachineCell: View {
  var snapshot: FleetSnapshot
  var name: String
  var wide: Bool
  var body: some View {
    if let machine = snapshot.fleet.machines[name] {
      let status = snapshot.status(name)
      let icon = DeviceIcon(
        machine: machine, status: status, size: wide ? 22 : 24, badge: 8, problemsOnly: true
      )
      .foregroundStyle(status == .offline ? Palette.muted : Palette.ink)
      if wide {
        HStack(spacing: 10) {
          icon.frame(width: 32)
          VStack(alignment: .leading, spacing: 3) {
            Text(name).font(.subheadline.weight(.semibold)).lineLimit(1)
            HStack(spacing: 4) {
              drift(status)
              ForEach(down(machine), id: \.offset) { _, service in
                ServiceIcon(service: service, health: "down", size: 18)
              }
            }
          }
          Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      } else {
        VStack(spacing: 4) {
          // The drift sits beside the icon, so the name keeps the full width.
          icon.frame(height: 28)
            .overlay(alignment: .topTrailing) { drift(status).fixedSize().offset(x: 22, y: -4) }
          Text(name).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
      }
    }
  }
  @ViewBuilder private func drift(_ status: MachineStatus) -> some View {
    if driftDescription(status) != nil {
      Text(status.label).font(.caption2.weight(.semibold)).monospacedDigit()
        .foregroundStyle(Palette.amber)
    } else if status == .offline, wide {
      Text("Offline").font(.caption2).foregroundStyle(Palette.muted)
    }
  }
  private func down(_ machine: Machine) -> [(offset: Int, element: Service)] {
    machine.services.enumerated().filter {
      snapshot.health["\(name)/\($0.offset)"].map(serviceIsDown) ?? false
    }
  }
}
