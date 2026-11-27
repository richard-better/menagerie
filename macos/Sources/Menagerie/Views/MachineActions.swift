import MenagerieCore
import SwiftUI

/// The selected machine's actions: the terminal on the left; on the right the
/// drift label beside the Sync it calls for, and the rarer actions.
struct MachineActions: View {
  @Bindable var model: Model
  var machine: Machine
  var openTerminal: () -> Void
  var body: some View {
    GlassEffectContainer {
      HStack(spacing: 8) {
        Button("Terminal", systemImage: "terminal", action: openTerminal)
          .disabled(!model.canOpenTerminal).tint(nil)
        Spacer()
        if let drift = driftDescription(model.status(model.selected)) {
          Text(model.status(model.selected).label).font(.title3).monospacedDigit()
            .foregroundStyle(Palette.amber).help(drift).accessibilityLabel(drift)
            .padding(.trailing, 4)
        }
        Button("Sync", systemImage: "arrow.trianglehead.2.clockwise", action: model.syncSelected)
          .buttonStyle(.glassProminent).tint(Palette.tint).disabled(!model.canDeploySelected)
          .help("Build and switch to your checkout")
        Menu("More", systemImage: "ellipsis") {
          Button("Roll Back…", systemImage: "arrow.uturn.backward") {
            model.requestRollback(model.selected)
          }
        }
        .labelStyle(.iconOnly).menuIndicator(.hidden).buttonStyle(.glass).fixedSize().tint(nil)
        .disabled(machine.sync == nil)
      }
      .buttonStyle(.glass).controlSize(.large)
    }
  }
}
