import SwiftUI

/// While Tailscale holds a job's connection for a check: what it waits for,
/// and the sign-in page again if it was closed.
struct SignInRow: View {
  @Environment(FleetStore.self) private var store
  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: "person.badge.key").foregroundStyle(Palette.amber)
      VStack(alignment: .leading, spacing: 2) {
        Text("Tailscale asks you to sign in").font(.subheadline.weight(.semibold))
        Text("The connection waits until you do.").font(.footnote).foregroundStyle(Palette.muted)
      }
      Spacer()
      Button("Sign In") { store.showSignIn() }.buttonStyle(.glass)
    }
  }
}
