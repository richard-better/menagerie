import MenagerieCore
import SwiftUI

/// The selected machine's actions: panels and terminal on the left, Sync and
/// the rarer actions on the right.
struct MachineActions: View {
  @Bindable var model: Model
  var machine: Machine
  var openTerminal: () -> Void
  var body: some View {
    GlassEffectContainer {
      HStack(spacing: 8) {
        Toggle("Changes", systemImage: "arrow.triangle.branch", isOn: $model.showsChanges)
          .help("Commits this machine is missing")
        Button("Terminal", systemImage: "terminal", action: openTerminal)
          .disabled(!model.canOpenTerminal)
        Toggle("Log", systemImage: "text.alignleft", isOn: $model.showsLog)
          .help("Output of the last sync")
        Spacer()
        Button("Sync", systemImage: "arrow.trianglehead.2.clockwise", action: model.syncSelected)
          .buttonStyle(.glassProminent).tint(Palette.tint).disabled(!model.canDeploySelected)
          .help("Build and switch to your checkout")
        Menu("More", systemImage: "ellipsis") {
          Button("Roll Back…", systemImage: "arrow.uturn.backward") {
            model.requestRollback(model.selected)
          }
        }
        .labelStyle(.iconOnly).menuIndicator(.hidden).buttonStyle(.glass).fixedSize()
        .disabled(machine.sync == nil)
      }
      .toggleStyle(.button).buttonStyle(.glass).controlSize(.large)
      // Neutral glass; only Sync carries the sage tint.
      .tint(nil)
    }
  }
}
