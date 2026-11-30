import FleetKit
import SwiftUI

/// How far a machine's build is from the branch, such as `↓2`, in amber. The
/// words are for VoiceOver. Nothing when the machine needs no sync.
struct DriftLabel: View {
  @Environment(FleetStore.self) private var store
  var status: MachineStatus
  var font: Font = .body
  var body: some View {
    if let words = driftDescription(status, reference: store.fleet.branch) {
      Text(status.label).font(font.weight(.medium)).monospacedDigit()
        .foregroundStyle(Palette.amber)
        .accessibilityLabel(words)
    }
  }
}
