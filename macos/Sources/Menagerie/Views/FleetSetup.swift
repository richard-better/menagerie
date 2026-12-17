import MenagerieCore
import SwiftUI

/// What an empty fleet shows: the way to a fleet file, which the app creates
/// with this Mac in it when there is none.
struct FleetSetup: View {
  var model: Model
  var body: some View {
    let missing = model.fleetProblem == .missing
    ContentUnavailableView {
      Label(missing ? "Set Up Your Fleet" : "Add Your Machines", systemImage: "desktopcomputer")
    } description: {
      Text(
        missing
          ? "Menagerie reads your machines from a fleet file. Create one that starts with this Mac."
          : "List your machines in the fleet file to watch and sync them here.")
    } actions: {
      if Tailnet.executable != nil && model.fleetProblemNote == nil {
        Button("Add Machines", systemImage: "plus") { model.focus = .tailnet }
      }
      Button(missing ? "Create Fleet File…" : "Edit Fleet File…", action: model.editFleet)
        .buttonStyle(.glassProminent).tint(Palette.tint)
    }
    .frame(maxWidth: .infinity).padding(.vertical, 48)
  }
}
