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
            DeviceIcon(
              machine: machine, status: model.status(name), size: 20, badge: 8,
              tint: AnyShapeStyle(.primary), problemsOnly: true
            )
            .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
              Text(name).font(.headline).lineLimit(1)
              if let job = model.jobs[name], !job.running, let result = job.result {
                Text(result).font(.callout)
                  .foregroundStyle(result == "Succeeded" ? Palette.green : Palette.amber)
                  .lineLimit(2).help(result)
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
        } else if let drift = driftDescription(model.status(name)) {
          // As in the window: the amber drift label, then the Sync it calls for.
          Text(model.status(name).label).monospacedDigit().foregroundStyle(Palette.amber)
            .help(drift).accessibilityLabel(drift)
          if machine.sync != nil {
            Button("Sync", systemImage: "arrow.trianglehead.2.clockwise", action: sync)
              .buttonStyle(.glassProminent).tint(Palette.tint)
              .help("Push your checkout’s commits, then build and switch \(name) to them")
              .accessibilityLabel("Sync \(name)")
          }
        }
      }
      if !machine.services.isEmpty {
        HStack(spacing: 4) {
          ForEach(machine.services.enumerated(), id: \.offset) { index, service in
            if let url = URL(string: service.url) {
              Link(destination: url) {
                ServiceIcon(
                  service: service, health: model.health["\(name)/\(index)"], onGlass: true,
                  problemsOnly: true)
              }
              .help(service.name)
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
