import MenagerieCore
import SwiftUI

struct MeshView: View {
  typealias Node = MeshPreview.Node
  let model: Model
  let fleet: Fleet
  @State private var mesh: MeshPreview
  @State private var moved: [Node: CGPoint] = [:]
  @State private var dragOrigin: CGPoint?
  @State private var hovered: Node?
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
      let trace = hovered.map { mesh.trace(from: $0) } ?? []
      let highlight = hovered.flatMap { node in links[node].map { color(node, $0) } }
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
                  with: .color(Palette.muted.opacity(0.11)))
              }
            }
          }
          ForEach(nodes, id: \.self) { node in
            if case .vpn = node, let host = mesh.host,
              let gateway = points[node], let machine = points[.device(host)]
            {
              MeshHostingLink(gateway: gateway, host: machine)
                .stroke(
                  Palette.muted, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 5])
                )
                .opacity(trace.isEmpty || trace.contains(node) ? 0.8 : 0.2)
            }
            if let next = links[node], let start = points[node], let end = points[next] {
              let active = trace.contains(node)
              MeshLink(start: start, end: end).offset(y: -23)
                .stroke(
                  active ? (highlight ?? Palette.ink) : color(node, next),
                  style: StrokeStyle(lineWidth: active ? 3 : 2, lineCap: .round, lineJoin: .round)
                )
                .opacity(trace.isEmpty || active ? 1 : 0.2)
                .zIndex(active ? 1 : 0)
            }
          }
          .allowsHitTesting(false)
          ForEach(nodes, id: \.self) { node in
            if let point = points[node] {
              vertex(node)
                .frame(width: 174, height: 100, alignment: .top)
                .contentShape(.rect)
                .opacity(trace.isEmpty || trace.contains(node) ? 1 : 0.5)
                .onHover { inside in
                  guard case .device = node else { return }
                  if inside { hovered = node } else if hovered == node { hovered = nil }
                }
                .simultaneousGesture(
                  DragGesture(coordinateSpace: .named("mesh")).onChanged { drag in
                    let origin = dragOrigin ?? point
                    dragOrigin = origin
                    moved[node] = CGPoint(
                      x: min(max(88, origin.x + drag.translation.width), size.width - 88),
                      y: min(max(54, origin.y + drag.translation.height), size.height - 54))
                  }.onEnded { _ in dragOrigin = nil }
                )
                .position(point).zIndex(2)
            }
          }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(name: "mesh")
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
      }
      .scrollBounceBehavior(.basedOnSize)
      .onChange(of: proxy.size) { moved.removeAll() }
    }
    .toolbar {
      ToolbarItemGroup(placement: .primaryAction) {
        Button("Arrange", systemImage: "rectangle.3.group") { arrange() }
          .labelStyle(.titleAndIcon).help("Arrange nodes by route")
        Toggle("Show IPs", isOn: $showIPs)
          .toggleStyle(.button).labelStyle(.titleOnly)
          .help("Show simulated public IP addresses")
        Button("Reset Preview", systemImage: "arrow.counterclockwise") {
          arrange { mesh = MeshPreview(fleet) }
        }.help("Restore sample routes")
      }
    }
  }

  private func arrange(_ update: () -> Void = {}) {
    withAnimation(reduceMotion ? nil : .snappy(duration: 0.4)) {
      hovered = nil
      moved.removeAll()
      update()
    }
  }

  private func color(_ node: Node, _ next: Node) -> Color {
    if case .vpn = node { return Palette.graphLines[1] }
    switch next {
    case .device: return Palette.graphLines[2]
    case .vpn: return Palette.graphLines[1]
    case .internet: return Palette.muted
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
        MeshRoutePicker(mesh: mesh, name: name) { choice in
          arrange { mesh.select(choice, for: name) }
        }
      case .vpn:
        Text("NordVPN").fontWeight(.semibold)
        if let host = mesh.host { Text("On \(host)").foregroundStyle(Palette.muted) }
      case .internet(let city):
        Text(city.rawValue).fontWeight(.semibold)
        if showIPs { Text(city.ip).monospacedDigit().foregroundStyle(Palette.muted) }
      }
    }.lineLimit(1).truncationMode(.middle)
  }
}
