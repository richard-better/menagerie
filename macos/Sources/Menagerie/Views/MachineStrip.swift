import MenagerieCore
import SwiftUI

/// The fleet as a row of device icons across the top of the window; the
/// selected machine is bright and the panel below points at it.
struct MachineStrip: View {
  @Bindable var model: Model
  var body: some View {
    HStack(spacing: 0) {
      ForEach(model.fleet?.order ?? [], id: \.self) { name in
        if let machine = model.fleet?.machines[name] {
          item(name, machine)
        }
      }
    }
  }
  private func item(_ name: String, _ machine: Machine) -> some View {
    let selected = model.selected == name
    let status = model.status(name)
    return Button {
      model.selected = name
    } label: {
      VStack(spacing: 6) {
        DeviceIcon(
          machine: machine, status: status, size: 28, badge: 9,
          tint: AnyShapeStyle(selected ? Palette.ink : Palette.muted))
        HStack(spacing: 4) {
          Text(name).lineLimit(1).truncationMode(.middle)
          if model.jobs[name]?.running == true {
            ProgressView().controlSize(.mini)
          } else if status.needsSync {
            Text(status.label).monospacedDigit().foregroundStyle(Palette.amber)
          }
        }
        .font(.callout)
        .foregroundStyle(selected ? Palette.ink : Palette.muted)
      }
      .padding(8)
      .frame(maxWidth: .infinity).contentShape(.rect)
      .hoverHighlight()
    }
    .buttonStyle(.plain)
    .padding(.horizontal, 4)
    .help([machine.role, driftDescription(status)].compactMap(\.self).joined(separator: "\n"))
    .accessibilityLabel(machineAccessibilityLabel(name, status: status))
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}
