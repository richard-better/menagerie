import MenagerieCore
import SwiftUI

/// One machine in the popover. Clicking it opens the fleet window on that machine;
/// the Sync action stays on the far right, and services sit under the name.
struct PopoverMachineRow: View {
  var model: Model
  var name: String
  var machine: Machine
  var open: () -> Void
  /// The service icon under the pointer, which shows its name above it.
  @State private var hoveredService: Int?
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
              // Only a sync that went wrong; one that worked, or that was
              // cancelled, needs no words.
              if let job = model.jobs[name], JobState.failed(job), let result = job.result,
                result != "Cancelled"
              {
                Text(result).font(.callout).foregroundStyle(Palette.amber)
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
              // A tooltip shows only while the app is active, and the popover
              // opens without activating it, so the icon draws its own.
              .overlay(alignment: .top) {
                if hoveredService == index {
                  // A zero-height frame at the icon's top, which the bubble
                  // overflows upwards from.
                  ServiceTooltip(name: service.name)
                    .frame(height: 0, alignment: .bottom).offset(y: -6)
                    .transition(.opacity)
                }
              }
              .zIndex(hoveredService == index ? 1 : 0)
              .onHover { inside in
                // Moving to the next icon may enter it before leaving this one.
                if inside {
                  hoveredService = index
                } else if hoveredService == index {
                  hoveredService = nil
                }
              }
            }
          }
        }
        .animation(.easeOut(duration: 0.12), value: hoveredService)
        // Under the name: the device icon's 32 pt plus 10 pt spacing.
        .padding(.leading, 42)
      }
    }
    .padding(.horizontal, 10).padding(.vertical, 8)
    .hoverHighlight(concentric: true)
  }
  private func show() {
    model.selected = name
    open()
  }
  private func sync() { model.deploy(name, action: .sync) }
}
