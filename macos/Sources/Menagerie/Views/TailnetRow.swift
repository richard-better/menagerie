import MenagerieCore
import SwiftUI

struct TailnetRow: View {
  let model: Model
  let peer: Tailnet.Peer
  let detail: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showProgress = false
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
    let adding = model.addingPeer == peer.id
    let os = peer.os == "linux" ? "Linux" : peer.os
    let summary = ([os] + peer.tags + [peer.address]).filter { !$0.isEmpty }.joined(
      separator: " · ")
    HStack(spacing: 13) {
      Image(systemName: symbol).font(.system(size: 24))
        .cornerBadge(size: 9) {
          StatusDot(status: peer.online ? .online : .offline, size: 9)
        }.frame(width: 28)
      VStack(alignment: .leading, spacing: 3) {
        Text(peer.name).font(.body.weight(.semibold)).lineLimit(1).truncationMode(.middle)
          .help(peer.dns.isEmpty ? peer.name : peer.dns)
        Button {
          copy(peer.address)
        } label: {
          Text(summary).font(.callout).monospacedDigit().foregroundStyle(Palette.muted)
            .lineLimit(1).truncationMode(.middle)
        }.buttonStyle(.plain).help("Copy \(peer.address)")
          .accessibilityHint("Copy IP address")
      }.frame(maxWidth: .infinity, alignment: .leading)
      if !detail {
        if adding && showProgress {
          ProgressView().controlSize(.small).frame(width: 30, height: 30)
        } else {
          Button {
            if let configured {
              model.selected = configured
              model.focus = nil
            } else {
              Task { await model.addToFleet(peer) }
            }
          } label: {
            Image(systemName: configured == nil ? "plus" : "checkmark")
              .font(.body.weight(.semibold)).foregroundStyle(Palette.accent)
              .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
              .frame(width: 30, height: 30).contentShape(.circle)
          }
          .buttonStyle(.plain)
          .glassEffect(configured == nil ? .regular.interactive() : .identity, in: .circle)
          .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: configured)
          .disabled(configured == nil && (model.addingPeer != nil || model.fleetProblemNote != nil))
          .help(configured.map { "Show \($0) in Fleet" } ?? "Add \(peer.name) to Fleet")
          .accessibilityLabel(
            configured.map { "In fleet. Show \($0)" } ?? "Add \(peer.name) to Fleet")
        }
      }
    }.padding(.horizontal, 14).frame(minHeight: 64)
      .background(Palette.raised.opacity(0.65), in: .rect(cornerRadius: 12))
      .task(id: adding) {
        showProgress = false
        guard adding else { return }
        try? await Task.sleep(for: .milliseconds(150))
        if !Task.isCancelled { showProgress = true }
      }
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
