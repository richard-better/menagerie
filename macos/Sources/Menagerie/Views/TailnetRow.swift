import MenagerieCore
import SwiftUI

struct TailnetRow: View {
  let model: Model
  let peer: Tailnet.Peer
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
    HStack(spacing: 14) {
      Image(systemName: symbol).font(.system(size: 23))
        .cornerBadge(size: 9) {
          StatusDot(status: peer.online ? .online : .offline, size: 9)
        }.frame(width: 36)
      VStack(alignment: .leading, spacing: 3) {
        Text(peer.name).font(.body.weight(.medium)).lineLimit(1).truncationMode(.middle)
        Text(peer.os == "linux" ? "Linux" : peer.os).font(.callout).foregroundStyle(Palette.muted)
      }.help(peer.dns)
      Spacer()
      Button {
        copy(peer.address)
      } label: {
        Text(peer.address).monospacedDigit().foregroundStyle(Palette.muted)
          .lineLimit(1).truncationMode(.middle)
      }.buttonStyle(.plain).help("Copy \(peer.address)")
      Group {
        if peer.online && !["ios", "tvos", "android"].contains(peer.os.lowercased()) {
          Button("SSH", systemImage: "terminal") { signingIn = true }
            .buttonStyle(.glass).help("Connect to \(peer.name) over SSH")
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
        } else {
          Color.clear.frame(height: 1)
        }
      }.frame(width: 82)
    }.padding(.vertical, 12).contentShape(.rect)
      .contextMenu {
        Button("Copy IP Address") { copy(peer.address) }
        if !peer.dns.isEmpty { Button("Copy DNS Name") { copy(peer.dns) } }
      }
  }

  private func copy(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
  }
}
