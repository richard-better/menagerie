import MenagerieCore
import SwiftUI

struct MeshView: View {
  typealias Node = MeshPreview.Node
  let model: Model
  let fleet: Fleet
  let mesh: MeshPreview
  @State private var moved: [Node: CGPoint] = [:]
  @State private var dragOrigin: CGPoint?
  @State private var hovered: String?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    GeometryReader { proxy in
      let layout = mesh.layout(in: proxy.size)
      let size = CGSize(width: proxy.size.width, height: layout.height)
      let points = layout.points.merging(moved) { _, manual in manual }
      let trace = hovered.map { mesh.path(for: $0) } ?? []
      let active = hovered.map { mesh.hops(for: $0) } ?? []
      let nodes =
        mesh.names.map(Node.device)
        + mesh.vpnExits
        + MeshPreview.City.allCases.map(Node.internet).filter { points[$0] != nil }
      ScrollView {
        ZStack {
          ForEach(mesh.hops, id: \.self) { hop in
            if let start = points[hop.from], let end = points[hop.to] {
              let selected = active.contains(hop)
              let tint = selected ? traceColor(trace) : color(hop)
              let link = MeshLink(start: start, end: end)
              let depth = selected ? 1.0 : (caption(hop) == nil ? 0 : 0.5)
              link
                .stroke(
                  tint,
                  style: StrokeStyle(lineWidth: selected ? 3 : 2, lineCap: .round, lineJoin: .round)
                )
                .opacity(trace.isEmpty || selected ? 1 : 0.2)
                .allowsHitTesting(false)
                .zIndex(depth)
              if let label = caption(hop), abs(end.x - start.x) > 205 {
                Text(label).font(.callout.weight(.medium)).foregroundStyle(tint)
                  .padding(.horizontal, 6).padding(.vertical, 2).background(Palette.panel)
                  .position(link.midpoint(in: size))
                  .opacity(trace.isEmpty || selected ? 1 : 0.2)
                  .allowsHitTesting(false)
                  .zIndex(depth)
              }
            }
          }
          ForEach(nodes, id: \.self) { node in
            if let point = points[node] {
              vertex(node)
                .frame(width: 174, height: 100, alignment: .top)
                .contentShape(.rect)
                .opacity(trace.isEmpty || trace.contains(node) ? 1 : 0.5)
                .onHover { inside in
                  guard case .device(let name) = node else { return }
                  if inside { hovered = name } else if hovered == name { hovered = nil }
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
      ToolbarItem(placement: .primaryAction) {
        Button("Reset Preview", systemImage: "arrow.counterclockwise") {
          arrange { model.mesh = MeshPreview(fleet) }
        }.help("Restore sample routes")
      }
    }
  }

  private func arrange(_ update: () -> Void) {
    withAnimation(reduceMotion ? nil : .snappy(duration: 0.4)) {
      hovered = nil
      moved.removeAll()
      update()
    }
  }

  private func vpnColor(_ node: Node) -> Color {
    let colors = [1, 3, 4, 5]
    let index = mesh.vpnExits.firstIndex(of: node) ?? 0
    return Palette.graphLines[colors[index % colors.count]]
  }

  private func traceColor(_ trace: [Node]) -> Color {
    if let last = trace.last, case .vpn = last { return vpnColor(last) }
    return trace.count == 3 ? Palette.graphLines[2] : Palette.muted
  }

  private func color(_ hop: MeshPreview.Hop) -> Color {
    if case .device(let name) = hop.from, case .device = hop.to {
      return traceColor(mesh.path(for: name))
    }
    if case .vpn = hop.to { return vpnColor(hop.to) }
    return Palette.muted
  }

  private func caption(_ hop: MeshPreview.Hop) -> String? {
    switch hop.to {
    case .device: return "Tailscale"
    case .vpn: return "VPN tunnel"
    case .internet: return nil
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
            vpnColor(node))
        case .internet: Image(systemName: "globe").font(.title).accessibilityHidden(true)
        }
      }
      .frame(width: 54, height: 54)
      .background(Palette.raised, in: Circle())
      .padding(.bottom, 2)
      switch node {
      case .device(let name):
        Text(name).fontWeight(.semibold).help(name)
        MeshRoutePicker(mesh: mesh, name: name) { choice, clients in
          arrange { model.mesh?.select(choice, for: name, releasing: clients) }
        }.controlSize(.small)
      case .vpn(let country, let city):
        if let host = mesh.host {
          Text(node.title).fontWeight(.semibold)
            .help("\(country.rawValue) via \(host)")
            .accessibilityLabel("\(node.title) on \(host)")
        }
        Text(country.ip(city: city)).monospacedDigit().foregroundStyle(Palette.muted)
      case .internet(let city):
        Text(city.rawValue).fontWeight(.semibold)
        Text(city.ip).monospacedDigit().foregroundStyle(Palette.muted)
      }
    }.lineLimit(1).truncationMode(.middle)
  }
}
