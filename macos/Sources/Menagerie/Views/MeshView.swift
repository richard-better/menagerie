import MenagerieCore
import SwiftUI

struct MeshView: View {
  typealias Node = MeshPreview.Node
  let model: Model
  let fleet: Fleet
  @State private var mesh: MeshPreview
  @State private var moved: [Node: CGPoint] = [:]
  @State private var dragOrigin: CGPoint?
  @State private var showIPs = true
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  init(model: Model, fleet: Fleet) {
    self.model = model
    self.fleet = fleet
    _mesh = State(initialValue: MeshPreview(fleet))
  }

  var body: some View {
    GeometryReader { proxy in
      let layout = mesh.layout(in: proxy.size)
      let size = CGSize(width: proxy.size.width, height: layout.height)
      let points = layout.points.merging(moved) { _, manual in manual }
      let links = mesh.links
      let nodes =
        mesh.names.map(Node.device)
        + MeshPreview.City.allCases.flatMap {
          [Node.vpn($0), .internet($0)]
        }.filter { points[$0] != nil }
      ScrollView {
        ZStack {
          Canvas { context, size in
            for y in stride(from: 8.0, to: size.height, by: 16) {
              for x in stride(from: 8.0, to: size.width, by: 16) {
                context.fill(
                  Path(ellipseIn: CGRect(x: x, y: y, width: 1.6, height: 1.6)),
                  with: .color(Palette.muted.opacity(0.2)))
              }
            }
          }
          ForEach(nodes, id: \.self) { node in
            if let next = links[node], let start = points[node], let end = points[next] {
              MeshLink(start: start, end: end).offset(y: -23)
                .stroke(
                  color(node, next),
                  style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
          }
          .allowsHitTesting(false)
          ForEach(nodes, id: \.self) { node in
            if let point = points[node] {
              vertex(node)
                .frame(width: 174, height: 100, alignment: .top)
                .contentShape(.rect)
                .simultaneousGesture(
                  DragGesture(coordinateSpace: .named("mesh")).onChanged { drag in
                    let origin = dragOrigin ?? point
                    dragOrigin = origin
                    moved[node] = CGPoint(
                      x: min(max(88, origin.x + drag.translation.width), size.width - 88),
                      y: min(max(54, origin.y + drag.translation.height), size.height - 54))
                  }.onEnded { _ in dragOrigin = nil }
                )
                .position(point)
            }
          }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(name: "mesh")
      }
      .scrollBounceBehavior(.basedOnSize)
      .onChange(of: proxy.size) { moved.removeAll() }
    }
    .toolbar {
      ToolbarItemGroup(placement: .primaryAction) {
        Button("Arrange", systemImage: "rectangle.3.group") { arrange() }
          .labelStyle(.titleAndIcon).help("Arrange nodes by route")
        Toggle("Show IP Addresses", systemImage: "number", isOn: $showIPs)
          .help("Show simulated public IP addresses")
        Button("Reset Preview", systemImage: "arrow.counterclockwise") {
          arrange { mesh = MeshPreview(fleet) }
        }.help("Restore sample routes")
      }
    }
  }

  private func arrange(_ update: () -> Void = {}) {
    withAnimation(reduceMotion ? nil : .snappy(duration: 0.4)) {
      moved.removeAll()
      update()
    }
  }

  private func color(_ node: Node, _ next: Node) -> Color {
    if case .vpn = node { return Palette.graphLines[1] }
    switch next {
    case .device: return Palette.graphLines[2]
    case .vpn: return Palette.graphLines[1]
    case .internet: return Palette.graphLines[0]
    }
  }

  @ViewBuilder private func vertex(_ node: Node) -> some View {
    VStack(spacing: 3) {
      Group {
        switch node {
        case .device(let name):
          if let machine = fleet.machines[name] {
            DeviceIcon(machine: machine, status: model.status(name), size: 25, badge: 9)
          }
        case .vpn:
          Image(systemName: "shield.lefthalf.filled").font(.title).foregroundStyle(
            Palette.graphLines[1])
        case .internet(let city): Text(city.flag).font(.title)
        }
      }
      .frame(width: 54, height: 54)
      .background(Palette.raised, in: Circle())
      .padding(.bottom, 2)
      switch node {
      case .device(let name):
        Text(name).fontWeight(.semibold).help(name)
        if mesh.serving(name) {
          Text("Exit node · Direct").foregroundStyle(Palette.graphLines[0])
            .help("Move clients to another exit before changing this route")
        } else {
          routePicker(name)
        }
      case .vpn(let city):
        Text("NordVPN · \(city.rawValue)").fontWeight(.semibold)
        if let host = mesh.host { Text("On \(host)").foregroundStyle(Palette.muted) }
      case .internet(let city):
        Text(city.rawValue).fontWeight(.semibold)
        if showIPs { Text(city.ip).monospacedDigit().foregroundStyle(Palette.muted) }
      }
    }.lineLimit(1).truncationMode(.middle)
  }

  private func routePicker(_ name: String) -> some View {
    let selected = mesh.routes[name] ?? mesh.direct(name)
    let title: String =
      switch selected {
      case .device(let peer): peer
      case .vpn: "NordVPN"
      case .internet: "Direct"
      }
    return Menu {
      Picker(
        "Internet via",
        selection: Binding(
          get: { selected },
          set: { choice in
            arrange { mesh.select(choice, for: name) }
          })
      ) {
        Text("Direct").tag(mesh.direct(name))
        Section("Tailscale exit nodes") {
          ForEach(mesh.exits(for: name), id: \.self) { peer in
            Text(peer).tag(Node.device(peer))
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
      HStack(spacing: 4) {
        Text(title)
        Image(systemName: "chevron.up.chevron.down").font(.caption2)
      }.foregroundStyle(color(.device(name), selected))
    }
    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize(
      horizontal: false, vertical: true
    )
    .frame(maxWidth: 168)
    .accessibilityLabel("Internet via for \(name)").accessibilityValue(title)
    .help("Preview a route for \(name)")
  }
}
