import MenagerieCore
import SwiftUI

struct TailnetRow: View {
  let model: Model
  let peer: Tailnet.Peer
  var detail = false
  @Binding var ownershipOverride: Bool?
  init(
    model: Model, peer: Tailnet.Peer, detail: Bool = false,
    override: Binding<Bool?> = .constant(nil)
  ) {
    self.model = model
    self.peer = peer
    self.detail = detail
    _ownershipOverride = override
  }
  @State private var signingIn = false
  @State private var user = ""

  private var symbol: String {
    switch peer.os.lowercased() {
    case "ios": "iphone"
    case "android": "smartphone"
    case "linux": "server.rack"
    case "macos": "desktopcomputer"
    case "tvos": "appletv"
    default: "display"
    }
  }

  var body: some View {
    let configured = peer.configuredName(in: model.fleet)
    let canConnect = peer.online && peer.device != .phone && peer.device != .box
    HStack(spacing: 14) {
      Image(systemName: symbol).font(.system(size: 23))
        .cornerBadge(size: 9) {
          StatusDot(status: peer.online ? .online : .offline, size: 9)
        }.frame(width: 36)
      VStack(alignment: .leading, spacing: 3) {
        Text(peer.name).font(.body.weight(.medium)).lineLimit(1).truncationMode(.middle)
        Text(([peer.os == "linux" ? "Linux" : peer.os] + peer.tags).joined(separator: " · ")).font(
          .callout
        ).foregroundStyle(Palette.muted)
      }.help(peer.dns)
      Spacer()
      Button {
        copy(peer.address)
      } label: {
        Text(peer.address).monospacedDigit().foregroundStyle(Palette.muted)
          .lineLimit(1).truncationMode(.middle)
      }.buttonStyle(.plain).help("Copy \(peer.address)")
      if !detail {
        Group {
          if let configured {
            Button {
              model.selected = configured
              model.focus = nil
            } label: {
              Image(systemName: "checkmark").foregroundStyle(Palette.accent).frame(
                width: 30, height: 30)
            }.buttonStyle(.plain).help("Show \(configured) in Fleet")
              .accessibilityLabel("In fleet. Show \(configured)")
          } else if model.addingPeer == peer.id {
            ProgressView().controlSize(.small)
          } else {
            Button {
              Task { await model.addToFleet(peer) }
            } label: {
              Image(systemName: "plus").fontWeight(.semibold).frame(width: 28, height: 28)
            }.buttonStyle(.glassProminent).tint(Palette.tint).buttonBorderShape(.circle)
              .disabled(model.addingPeer != nil || model.fleetProblemNote != nil)
              .help("Add \(peer.name) to Fleet").accessibilityLabel("Add \(peer.name) to Fleet")
          }
        }.frame(width: 36, height: 36)
      }
    }.padding(.horizontal, 16).padding(.vertical, 11)
      .background(Palette.raised.opacity(0.65), in: .rect(cornerRadius: 14))
      .contentShape(.rect)
      .popover(isPresented: $signingIn) {
        VStack(alignment: .leading, spacing: 12) {
          Text("SSH to \(peer.name)").font(.headline)
          TextField("Username", text: $user, prompt: Text(NSUserName()))
          HStack {
            Spacer()
            Button("Cancel") { signingIn = false }.keyboardShortcut(.cancelAction)
            Button("Connect") {
              signingIn = false
              model.connect(peer, user: user)
            }.keyboardShortcut(.defaultAction).disabled(peer.shell(user: user) == nil)
          }
        }.padding().frame(width: 270)
      }
      .contextMenu {
        if !detail && configured == nil {
          if canConnect {
            Button("SSH…", systemImage: "terminal") { signingIn = true }
          }
          if ownershipOverride != nil {
            Button("Use Tailscale Ownership") { ownershipOverride = nil }
          } else if peer.ownership == .mine {
            Button("Move to Other Devices") { ownershipOverride = false }
          } else {
            Button("Move to My Devices") { ownershipOverride = true }
          }
          Divider()
        }
        Button("Copy IP Address") { copy(peer.address) }
        if !peer.dns.isEmpty { Button("Copy DNS Name") { copy(peer.dns) } }
      }
  }

  private func copy(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
  }
}
