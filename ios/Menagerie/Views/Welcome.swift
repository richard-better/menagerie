import SwiftUI

/// Before there is a fleet file: open the one the Mac uses, or look around
/// the demo.
struct Welcome: View {
  var open: () -> Void
  var demo: () -> Void
  var body: some View {
    ContentUnavailableView {
      Label("No Fleet File", systemImage: "server.rack")
    } description: {
      Text(
        "Open your fleet file from iCloud Drive or Files, or copy fleet.yaml into Menagerie’s "
          + "folder. The iPhone reaches your machines over Tailscale.")
    } actions: {
      Button("Open Fleet File", action: open)
        .buttonStyle(.glassProminent).tint(Palette.tint)
      Button("Show the Demo", action: demo)
    }
  }
}
