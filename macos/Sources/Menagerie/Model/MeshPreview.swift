import Foundation
import MenagerieCore

/// A local routing sketch. Only names and device identities come from the fleet.
struct MeshPreview {
  enum Node: Hashable {
    case device(String)
    case vpn(City)
    case internet(City)
  }
  enum City: String, CaseIterable {
    case budapest = "Budapest"
    case vienna = "Vienna"
    case frankfurt = "Frankfurt"
    case london = "London"
    case amsterdam = "Amsterdam"
    case newYork = "New York"

    var flag: String {
      switch self {
      case .budapest: "🇭🇺"
      case .vienna: "🇦🇹"
      case .frankfurt: "🇩🇪"
      case .london: "🇬🇧"
      case .amsterdam: "🇳🇱"
      case .newYork: "🇺🇸"
      }
    }
    var ip: String {
      switch self {
      case .budapest: "203.0.113.24"
      case .vienna: "198.51.100.42"
      case .frankfurt: "198.51.100.8"
      case .london: "192.0.2.31"
      case .amsterdam: "192.0.2.56"
      case .newYork: "203.0.113.67"
      }
    }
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
      ?? names.dropFirst().first
    let clients = names.filter { [host] in $0 != host }
    remote = clients.dropFirst().first
    if let host, let first = clients.first {
      routes[first] = .vpn(.frankfurt)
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

  /// Follow traffic only. A VPN's host is not another hop on its route.
  func trace(from source: Node) -> Set<Node> {
    let links = links
    var path: Set<Node> = [source]
    var current = source
    while let next = links[current], path.insert(next).inserted { current = next }
    return path
  }

  mutating func select(_ node: Node, for name: String) {
    guard names.contains(name), clients(of: name).isEmpty else { return }
    switch node {
    case .device(let peer):
      guard exits(for: name).contains(peer) else { return }
    case .vpn:
      guard host != nil else { return }
    case .internet:
      routes[name] = nil
      return
    }
    routes[name] = node
  }

  var links: [Node: Node] {
    var result: [Node: Node] = [:]
    for name in names {
      let next = routes[name] ?? direct(name)
      result[.device(name)] = next
      if case .vpn(let city) = next { result[next] = .internet(city) }
    }
    return result
  }

  /// Pack each public connection's subtree into consecutive rows, with each
  /// gateway centered on the devices that use it.
  func layout(in size: CGSize) -> (height: CGFloat, points: [Node: CGPoint]) {
    let links = links
    var children: [Node: [Node]] = [:]
    var roots: [Node] = []
    for name in names {
      var node = Node.device(name)
      while let next = links[node] {
        if children[next, default: []].contains(node) { break }
        children[next, default: []].append(node)
        node = next
      }
      if case .internet = node, !roots.contains(node) { roots.append(node) }
    }
    let leaves = names.filter { children[.device($0)] == nil }.count
    let height = max(size.height, CGFloat(leaves) * 112)
    let step = height / CGFloat(max(1, leaves))
    var row = 0
    var points: [Node: CGPoint] = [:]
    func place(_ node: Node) {
      let start = row
      if let inputs = children[node] {
        for input in inputs { place(input) }
      } else {
        row += 1
      }
      let x: CGFloat
      if case .internet = node {
        x = size.width - 92
      } else {
        x = children[node] == nil ? 92 : size.width / 2
      }
      points[node] = CGPoint(x: x, y: CGFloat(start + row) * step / 2)
    }
    for root in roots { place(root) }
    return (height, points)
  }
}
