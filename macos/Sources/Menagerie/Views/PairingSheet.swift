import MenagerieCore
import SwiftUI

/// Shows the code that gives an iPhone this Mac's fleet.
struct PairingSheet: View {
  @Environment(\.dismiss) private var dismiss
  @State private var session: PairingSession
  @State private var round = 0
  init(fleetPath: String) {
    _session = State(initialValue: PairingSession(offer: PairingOffer(fleetPath: fleetPath)))
  }
  var body: some View {
    VStack(spacing: 16) {
      content.frame(maxHeight: .infinity)
      HStack {
        Spacer()
        switch session.state {
        case .paired:
          Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            .buttonStyle(.glassProminent).tint(Palette.tint)
        case .expired, .failed:
          Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
          Button(session.state == .expired ? "Show New Code" : "Try Again") { round += 1 }
            .keyboardShortcut(.defaultAction).buttonStyle(.glassProminent).tint(Palette.tint)
        case .starting, .showing:
          Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
        }
      }
      .buttonStyle(.glass).controlSize(.large)
    }
    .padding(20).frame(width: 380, height: 460)
    .task(id: round) { await session.run() }
  }
  @ViewBuilder private var content: some View {
    switch session.state {
    case .starting: ProgressView()
    case .showing(let invitation):
      VStack(spacing: 16) {
        Text("Pair an iPhone").font(.title2.bold())
        QRCode(text: invitation.url.absoluteString).frame(width: 232, height: 232)
          .accessibilityLabel("Pairing code")
        Text(
          session.refusal
            ?? "Scan this with the iPhone’s camera. Menagerie and Tailscale have to be on the iPhone. The code works once, for five minutes."
        )
        .foregroundStyle(session.refusal == nil ? Palette.muted : Palette.amber)
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
      }
    case .paired(let name):
      ContentUnavailableView(
        "Paired with \(name)", systemImage: "checkmark.circle",
        description: Text(
          "It has your fleet now. Later changes to the fleet file reach it while this Mac runs an up-to-date agent and shares it on Tailscale, which Settings can turn on."
        ))
    case .expired:
      ContentUnavailableView(
        "Code Expired", systemImage: "clock",
        description: Text("Show a new one to pair an iPhone."))
    case .failed(let reason):
      ContentUnavailableView(
        "Couldn’t Show a Code", systemImage: "network.slash", description: Text(reason))
    }
  }
}
