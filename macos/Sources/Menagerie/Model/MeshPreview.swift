import Foundation
import MenagerieCore

/// A local routing sketch. Only names and device identities come from the fleet.
struct MeshPreview {
  enum Node: Hashable {
    case device(String)
    case vpn(Country, city: String? = nil)
    case internet(City)

    var country: Country? {
      if case .vpn(let country, _) = self { return country }
      return nil
    }

    var destination: String {
      switch self {
      case .internet: "Direct"
      case .device(let peer): peer
      case .vpn(let country, let city): city ?? country.rawValue
      }
    }

    var title: String {
      country == nil ? destination : "NordVPN · \(destination)"
    }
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

  /// Sample destinations only. Automatic and city-specific routes are distinct.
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

    var locations: (flag: String, cities: [String]) {
      switch self {
      case .australia: ("au", ["Sydney", "Melbourne"])
      case .austria: ("at", ["Vienna"])
      case .belgium: ("be", ["Brussels"])
      case .brazil: ("br", ["São Paulo"])
      case .canada: ("ca", ["Toronto", "Montreal", "Vancouver"])
      case .czechia: ("cz", ["Prague"])
      case .denmark: ("dk", ["Copenhagen"])
      case .finland: ("fi", ["Helsinki"])
      case .france: ("fr", ["Paris", "Marseille"])
      case .germany: ("de", ["Frankfurt", "Berlin", "Hamburg"])
      case .hungary: ("hu", ["Budapest"])
      case .ireland: ("ie", ["Dublin"])
      case .italy: ("it", ["Milan", "Rome"])
      case .japan: ("jp", ["Tokyo", "Osaka"])
      case .netherlands: ("nl", ["Amsterdam"])
      case .norway: ("no", ["Oslo"])
      case .poland: ("pl", ["Warsaw", "Kraków"])
      case .portugal: ("pt", ["Lisbon"])
      case .romania: ("ro", ["Bucharest"])
      case .singapore: ("sg", ["Singapore"])
      case .spain: ("es", ["Madrid", "Barcelona"])
      case .sweden: ("se", ["Stockholm"])
      case .switzerland: ("ch", ["Zurich"])
      case .unitedKingdom: ("gb", ["London", "Manchester"])
      case .unitedStates: ("us", ["Chicago", "New York", "Los Angeles", "Seattle", "Miami"])
      }
    }

    func ip(city: String?) -> String {
      let index = Self.allCases.firstIndex(of: self) ?? 0
      let offset = city.flatMap { locations.cities.firstIndex(of: $0) } ?? -1
      return "192.0.2.\(index * 8 + offset + 2)"
    }
  }

  private(set) var recent: [Node] = [
    .vpn(.germany), .vpn(.japan, city: "Tokyo"), .vpn(.unitedStates, city: "Chicago"),
  ]

  func suggestedLocations(current: Node, draft: Node?) -> [Node] {
    let countries = recent.compactMap(\.country)
    return (countries + Country.allCases.filter { !countries.contains($0) }).map { country in
      if let draft, draft.country == country { return draft }
      if current.country == country { return current }
      return recent.first { $0.country == country } ?? .vpn(country)
    }
  }

  func locations(matching text: String) -> [Node] {
    let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
    var results: [Node] = []
    for country in Country.allCases {
      if query.isEmpty || country.rawValue.localizedStandardContains(query) {
        results.append(.vpn(country))
      }
      if !query.isEmpty {
        for city in country.locations.cities where city.localizedStandardContains(query) {
          results.append(.vpn(country, city: city))
        }
      }
    }
    return results
  }

  var vpnExits: [Node] {
    var seen = Set<Node>()
    return names.compactMap { routes[$0] }.filter { route in
      guard case .vpn = route else { return false }
      return seen.insert(route).inserted
    }
  }

  func sharing(_ route: Node, excluding name: String? = nil) -> [String] {
    names.filter { $0 != name && routes[$0] == route }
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
    guard let route = routes[name] else { return [source, direct(name)] }
    switch route {
    case .device(let peer): return [source, .device(peer), direct(peer)]
    case .vpn:
      if let host, host != name { return [source, .device(host), route] }
      return [source, route]
    case .internet: return [source, direct(name)]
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
    case .vpn(let country, let city):
      guard host != nil, city == nil || country.locations.cities.contains(where: { $0 == city })
      else { return }
      recent = [node] + recent.filter { $0.country != country }.prefix(2)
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
