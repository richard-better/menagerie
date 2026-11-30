import FleetKit
import SwiftUI

/// One machine in the fleet: its icon, badged only when offline, its name and
/// drift, a running or finished job, and its services, badged only when down.
struct MachineCard: View {
  @Environment(FleetStore.self) private var store
  var name: String
  var open: () -> Void
  var body: some View {
    if let machine = store.fleet.machines[name] {
      let status = store.status(name)
      VStack(alignment: .leading, spacing: 12) {
        Button(action: open) {
          HStack(spacing: 14) {
            DeviceIcon(machine: machine, status: status, size: 26, badge: 9, problemsOnly: true)
              .foregroundStyle(status.online || status == .noAgent ? Palette.ink : Palette.muted)
              .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
              Text(name).font(.headline).foregroundStyle(Palette.ink)
              if let job = store.jobs[name] {
                JobLine(job: job)
              }
            }
            Spacer()
            DriftLabel(status: status)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
              .foregroundStyle(Palette.muted)
          }
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
          machineAccessibilityLabel(name, status: status, reference: store.fleet.branch))
        if !machine.services.isEmpty {
          HStack(spacing: 8) {
            ForEach(machine.services.enumerated(), id: \.offset) { index, service in
              if let url = URL(string: service.url) {
                Link(destination: url) {
                  ServiceIcon(
                    service: service, health: store.health(name, service: index),
                    problemsOnly: true)
                }
              }
            }
          }
          // Under the name: the icon's 40 pt and the 14 pt between.
          .padding(.leading, 54)
        }
      }
      .card()
    }
  }
}
