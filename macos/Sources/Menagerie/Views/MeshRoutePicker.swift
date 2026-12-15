import SwiftUI

struct MeshRoutePicker: View {
  typealias Node = MeshPreview.Node
  let mesh: MeshPreview
  let name: String
  let select: @MainActor (Node, [String]) -> Void
  private struct Change {
    let choice: Node
    let clients: [String]
  }
  @State private var pending: Change?

  private var selected: Node { mesh.routes[name] ?? mesh.direct(name) }

  private func title(_ node: Node) -> String {
    switch node {
    case .device(let peer): peer
    case .vpn(let country): "NordVPN · \(country.rawValue)"
    case .internet: "Direct"
    }
  }

  var body: some View {
    Menu {
      option("Direct", mesh.direct(name))
      let peers = mesh.exits(for: name)
      if !peers.isEmpty {
        Section("Tailscale exit nodes") {
          ForEach(peers, id: \.self) { peer in option(peer, .device(peer)) }
        }
      }
      if let host = mesh.host {
        Divider()
        Menu("NordVPN on \(host)") {
          ForEach(MeshPreview.Country.allCases, id: \.self) { country in
            option(country.rawValue, .vpn(country))
          }
        }
      }
    } label: {
      Text(title(selected))
    }
    .menuStyle(.button).buttonStyle(.bordered)
    .accessibilityLabel("Internet exit for \(name)").accessibilityValue(title(selected))
    .help("Preview a route for \(name)")
    .confirmationDialog(
      "Change the exit for \(name)?",
      isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
      titleVisibility: .visible, presenting: pending
    ) { change in
      Button("Switch to \(title(change.choice))") { select(change.choice, change.clients) }
      Button("Cancel", role: .cancel) {}
    } message: { change in
      Text(
        "This will also switch \(change.clients.formatted()) to Direct in the preview."
      )
    }
  }

  private func option(_ label: String, _ node: Node) -> some View {
    Button {
      guard selected != node else { return }
      let clients = mesh.clients(of: name)
      if clients.isEmpty {
        select(node, [])
      } else {
        pending = Change(choice: node, clients: clients)
      }
    } label: {
      if selected == node { Label(label, systemImage: "checkmark") } else { Text(label) }
    }
  }
}
