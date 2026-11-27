import MenagerieCore
import SwiftUI

/// One machine in the popover. Clicking it opens the fleet window on that machine;
/// the Sync action stays on the far right, and services sit under the name.
struct PopoverMachineRow: View {
  var model: Model
  var name: String
  var machine: Machine
  var open: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 12) {
        Button(action: show) {
          HStack(spacing: 10) {
            DeviceIcon(machine: machine, status: model.status(name), size: 20, badge: 8)
              .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
              Text(name).font(.headline).lineLimit(1)
              if let job = model.jobs[name], !job.running, let result = job.result {
                Text(result).font(.callout)
                  .foregroundStyle(result == "Succeeded" ? Palette.green : Palette.amber)
                  .lineLimit(2).help(result)
              } else if let role = machine.role {
                Text(role).font(.callout).foregroundStyle(Palette.muted).lineLimit(1)
              }
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(machineAccessibilityLabel(name, status: model.status(name)))
        .accessibilityHint("Opens the fleet window")
        if let job = model.jobs[name], job.running {
          ProgressView().controlSize(.small)
          Button("Cancel", action: job.cancel.cancel).buttonStyle(.glass)
        } else if model.status(name).needsSync {
          Button(action: sync) {
            Label(model.status(name).label, systemImage: "arrow.trianglehead.2.clockwise")
              .monospacedDigit()
          }
          .buttonStyle(.glassProminent)
          .help("Sync \(name): \(driftDescription(model.status(name)) ?? "")")
          .accessibilityLabel("Sync \(name)")
        }
      }
      if !machine.services.isEmpty {
        HStack(spacing: 4) {
          ForEach(machine.services.enumerated(), id: \.offset) { _, service in
            if let url = URL(string: service.url) {
              Link(destination: url) { ServiceIcon(service: service) }.help(service.name)
            }
          }
        }
        // Under the name: the device icon's 32 pt plus 10 pt spacing.
        .padding(.leading, 42)
      }
    }
    .padding(.horizontal, 10).padding(.vertical, 8)
    .hoverHighlight()
  }
  private func show() {
    model.selected = name
    open()
  }
  private func sync() { model.deploy(name, action: .sync) }
}
