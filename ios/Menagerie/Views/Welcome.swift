import SwiftUI

/// Before there is a fleet: pair with the Mac that has one, open its file, or
/// look around the demo.
struct Welcome: View {
  var pair: () -> Void
  var open: () -> Void
  var demo: () -> Void
  var body: some View {
    ContentUnavailableView {
      Label("Pair with Your Mac", systemImage: "laptopcomputer.and.iphone")
    } description: {
      Text(
        "On the Mac, choose Pair iPhone… from the Menagerie menu and scan the code. Both reach your "
          + "machines over Tailscale, signed in to the same account.")
    } actions: {
      Button("Scan Code", action: pair)
        .buttonStyle(.glassProminent).tint(Palette.tint)
      Button("Open Fleet File", action: open)
      Button("Show the Demo", action: demo)
    }
  }
}
