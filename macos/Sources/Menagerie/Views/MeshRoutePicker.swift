import SwiftUI

struct MeshRoutePicker: View {
  typealias Node = MeshPreview.Node
  let mesh: MeshPreview
  let name: String
  let select: @MainActor (Node) -> Void
  @State private var explaining = false

  var body: some View {
    let clients = mesh.clients(of: name)
    Group {
      if clients.isEmpty {
        picker
      } else {
        HStack(spacing: 6) {
          Text("Exit node").font(.callout).foregroundStyle(Palette.muted)
          Button("Direct", systemImage: "lock.fill") { explaining.toggle() }
            .buttonStyle(.bordered)
            .help("Why this route is locked")
            .accessibilityLabel("Direct route locked for \(name)")
            .popover(isPresented: $explaining, arrowEdge: .bottom) {
              VStack(alignment: .leading, spacing: 8) {
                Label("Direct route locked", systemImage: "lock.fill").font(.headline)
                if clients.count == 1, let client = clients.first {
                  Text(
                    "\(client) uses this exit. Choose Direct or another exit on that device first."
                  )
                  .fixedSize(horizontal: false, vertical: true)
                } else {
                  Text("Choose Direct or another exit for each device using this one.")
                    .fixedSize(horizontal: false, vertical: true)
                  ScrollView {
                    VStack(alignment: .leading) {
                      ForEach(clients, id: \.self) { Text($0).fontWeight(.medium) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                  }.frame(height: min(160, CGFloat(clients.count) * 22))
                }
              }.lineLimit(nil).padding().frame(width: 270)
            }
        }
      }
    }.controlSize(.small)
  }

  private var picker: some View {
    let selected = mesh.routes[name] ?? mesh.direct(name)
    let title: String =
      switch selected {
      case .device(let peer): peer
      case .vpn: "NordVPN"
      case .internet: "Direct"
      }
    return Menu {
      Picker("Internet via", selection: Binding(get: { selected }, set: select)) {
        Text("Direct").tag(mesh.direct(name))
        let peers = mesh.exits(for: name)
        if !peers.isEmpty {
          Section("Tailscale exit nodes") {
            ForEach(peers, id: \.self) { peer in Text(peer).tag(Node.device(peer)) }
          }
        }
        if let host = mesh.host {
          Section("NordVPN on \(host)") {
            ForEach(
              MeshPreview.City.allCases.filter { $0 != .budapest && $0 != .vienna }, id: \.self
            ) { city in
              Text("\(city.flag) \(city.rawValue)").tag(Node.vpn(city))
            }
          }
        }
      }.pickerStyle(.inline)
    } label: {
      Text(title)
    }
    .menuStyle(.button).buttonStyle(.bordered)
    .accessibilityLabel("Internet via for \(name)").accessibilityValue(title)
    .help("Preview a route for \(name)")
  }
}
