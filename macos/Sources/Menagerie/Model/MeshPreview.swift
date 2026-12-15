import Foundation
import MenagerieCore

/// A local routing sketch. Only names and device identities come from the fleet.
struct MeshPreview {
  enum Node: Hashable {
    case device(String)
    case vpn(Country)
    case internet(City)
  }
  enum City: String, CaseIterable {
    case budapest = "Budapest"
    case vienna = "Vienna"

    var ip: String {
      switch self {
      case .budapest: "203.0.113.24"
      case .vienna: "198.51.100.42"
      }
    }
  }

  /// Sample destinations only. Each country represents a separate simulated gateway.
  enum Country: String, CaseIterable {
    case australia = "Australia"
    case austria = "Austria"
    case belgium = "Belgium"
    case brazil = "Brazil"
    case canada = "Canada"
    case czechia = "Czechia"
    case denmark = "Denmark"
    case finland = "Finland"
    case france = "France"
    case germany = "Germany"
    case hungary = "Hungary"
    case ireland = "Ireland"
    case italy = "Italy"
    case japan = "Japan"
    case netherlands = "Netherlands"
    case norway = "Norway"
    case poland = "Poland"
    case portugal = "Portugal"
    case romania = "Romania"
    case singapore = "Singapore"
    case spain = "Spain"
    case sweden = "Sweden"
    case switzerland = "Switzerland"
    case unitedKingdom = "United Kingdom"
    case unitedStates = "United States"

    var ip: String { "192.0.2.\((Self.allCases.firstIndex(of: self) ?? 0) + 1)" }
  }

  let names: [String]
  let host: String?
  private let remote: String?
  private(set) var routes: [String: Node] = [:]

  init(_ fleet: Fleet) {
    names = fleet.order
    host =
      names.first {
        fleet.machines[$0]?.role?.localizedCaseInsensitiveContains("exit node") == true
      }
      ?? names.dropFirst().first ?? names.first
    let clients = names.filter { [host] in $0 != host }
    remote = clients.dropFirst().first
    if let host, let first = clients.first {
      routes[first] = .vpn(.germany)
      if let remote { routes[remote] = .device(host) }
    }
  }

  func direct(_ name: String) -> Node { .internet(name == remote ? .vienna : .budapest) }

  func exits(for name: String) -> [String] {
    names.filter { $0 != name && routes[$0] == nil }
  }

  func clients(of name: String) -> [String] {
    names.filter { routes[$0] == .device(name) }
  }

  struct Hop: Hashable {
    let from: Node
    let to: Node
  }

  /// A host can forward VPN traffic while its own connection remains direct.
  func path(for name: String) -> [Node] {
    let source = Node.device(name)
    switch routes[name] {
    case .device(let peer): return [source, .device(peer), direct(peer)]
    case .vpn(let country):
      if let host, host != name { return [source, .device(host), .vpn(country)] }
      return [source, .vpn(country)]
    default: return [source, direct(name)]
    }
  }

  func hops(for name: String) -> [Hop] {
    let nodes = path(for: name)
    return zip(nodes, nodes.dropFirst()).map { Hop(from: $0, to: $1) }
  }

  var hops: [Hop] {
    var seen = Set<Hop>()
    return names.flatMap { hops(for: $0) }.filter { seen.insert($0).inserted }
  }

  mutating func select(_ node: Node, for name: String, releasing clients: [String] = []) {
    guard names.contains(name), self.clients(of: name) == clients else { return }
    switch node {
    case .device(let peer):
      guard exits(for: name).contains(peer) else { return }
    case .vpn:
      guard host != nil else { return }
    case .internet:
      routes[name] = nil
      return
    }
    for client in clients { routes[client] = nil }
    routes[name] = node
  }

  /// Group sources by public destination. A gateway gets a single position
  /// between its clients, even when it forwards to several destinations.
  func layout(in size: CGSize) -> (height: CGFloat, points: [Node: CGPoint]) {
    var inputs: [Node: [Node]] = [:]
    var destinations: [Node] = []
    var sources: [Node: [Node]] = [:]
    for name in names {
      let path = path(for: name)
      if path.count == 3 { inputs[path[1], default: []].append(.device(name)) }
      guard let destination = path.last else { continue }
      if sources[destination] == nil { destinations.append(destination) }
      sources[destination, default: []].append(.device(name))
    }
    // Keep VPN clients together so a direct route never runs between them
    // through the icon of their shared host.
    let ordered = destinations.sorted { left, right in
      if case .vpn = left, case .internet = right { return true }
      return false
    }
    let groups = ordered.map { destination in
      (destination, (sources[destination] ?? []).filter { inputs[$0] == nil })
    }
    let rows = groups.reduce(0) { $0 + max(1, $1.1.count) }
    let height = max(size.height, CGFloat(rows) * 112)
    let step = height / CGFloat(max(1, rows))
    var row = 0
    var points: [Node: CGPoint] = [:]
    for (destination, devices) in groups {
      let count = max(1, devices.count)
      points[destination] = CGPoint(
        x: size.width - 92, y: (CGFloat(row) + CGFloat(count) / 2) * step)
      for (offset, device) in devices.enumerated() {
        points[device] = CGPoint(x: 92, y: (CGFloat(row + offset) + 0.5) * step)
      }
      row += count
    }

    // The VPN host may itself use another device for its own traffic.
    let gateways = names.map(Node.device).filter { inputs[$0] != nil }
    let columns = Dictionary(grouping: gateways) { gateway in
      inputs[gateway]?.contains { inputs[$0] != nil } == true ? 2 : 1
    }
    var bottom = height
    for column in columns.keys.sorted() {
      let x = 92 + (size.width - 184) * CGFloat(column) / CGFloat(columns.count + 1)
      var previousY: CGFloat = -56
      var centers: [(Node, CGFloat)] = []
      for gateway in columns[column] ?? [] {
        let ys = (inputs[gateway] ?? []).compactMap { points[$0]?.y }
        if let first = ys.min(), let last = ys.max() {
          centers.append((gateway, (first + last) / 2))
        }
      }
      for (node, ideal) in centers.sorted(by: { $0.1 < $1.1 }) {
        let y = max(previousY + 112, ideal)
        points[node] = CGPoint(x: x, y: y)
        previousY = y
      }
      bottom = max(bottom, previousY + 56)
    }
    return (bottom, points)
  }
}
