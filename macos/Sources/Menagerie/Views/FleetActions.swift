import MenagerieCore
import SwiftUI

/// What the window does for the whole fleet, as icons in one glass capsule at
/// the foot of the machines. What it does to one machine is in the toolbar.
struct FleetActions: View {
  let model: Model
  @Environment(\.openSettings) private var openSettings
  var body: some View {
    HStack(spacing: 0) {
      // One machine has no use for either; Settings and the menu add another.
      if Tailnet.executable != nil && !model.singleMachine {
        Button("Add Machines", systemImage: "plus") { model.focus = .tailnet }
          .help("Add machines from Tailscale")
        Button("Pair iPhone", systemImage: "iphone") { model.isPairing = true }
          .help("Pair an iPhone with this Mac").disabled(!model.canPair)
      }
      if model.usesNix {
        Button("Flake Updates", systemImage: "shippingbox") { model.focus = .inputs }
          .help("Review and update flake inputs")
      }
      Button("Settings", systemImage: "gearshape") { openSettings() }
        .help("Settings")
    }
    .labelStyle(.iconOnly).buttonStyle(FleetActionStyle())
    .padding(.horizontal, 4)
    .glassEffect(.regular.interactive(), in: .capsule)
    .overlay { Capsule().strokeBorder(Palette.ink.opacity(0.12)).allowsHitTesting(false) }
  }
}
