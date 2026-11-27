import MenagerieCore
import SwiftUI

/// The fleet as a row of device icons under the title bar; the selected machine
/// is bright and the panel below points at it.
struct MachineStrip: View {
  @Bindable var model: Model
  var body: some View {
    HStack(spacing: 0) {
      ForEach(model.fleet?.order ?? [], id: \.self) { name in
        if let machine = model.fleet?.machines[name] {
          Button {
            model.selected = name
          } label: {
            VStack(spacing: 7) {
              DeviceIcon(
                machine: machine, status: model.status(name), size: 28, badge: 9,
                tint: model.selected == name ? Palette.ink : Palette.muted)
              HStack(spacing: 4) {
                Text(name).lineLimit(1)
                // Only drift is worth words here: the strip has no Sync action.
                if model.status(name).needsSync {
                  Text(model.status(name).label).foregroundStyle(Palette.amber)
                }
              }.font(.caption)
            }.frame(maxWidth: .infinity).padding(.vertical, 10).contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityAddTraits(model.selected == name ? .isSelected : [])
        }
      }
    }
  }
}
