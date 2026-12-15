import Foundation

public struct FlakeGraph: Sendable {
  public struct Edge: Identifiable, Sendable {
    public let id: String
    public let target: String
    public let follows: String?
  }
  public let root: String
  public let links: [String: [Edge]]
  public let modified: [String: Date]
  public let pins: [String: String]
  public let nixpkgs: [String]

  public init(_ lock: FlakeLock) throws {
    typealias Object = [String: Any]
    guard let file = try JSONSerialization.jsonObject(with: Data(lock.text.utf8)) as? Object,
      let nodes = file["nodes"] as? [String: Object], let root = file["root"] as? String,
      nodes[root] != nil
    else { throw FleetError("Invalid lock graph.") }
    self.root = root
    var graph = [String: [Edge]]()
    var modified = [String: Date]()
    var pins = [String: String]()
    var nixpkgs = [String]()
    var remaining = 100_000
    func resolve(_ edge: Any?, depth: Int = 0) throws -> String {
      guard remaining > 0 else { throw FleetError("Too many flake input references.") }
      remaining -= 1
      if let key = edge as? String, nodes[key] != nil { return key }
      guard depth < 32, let path = edge as? [String] else {
        throw FleetError("Invalid follows path.")
      }
      var key = root
      for part in path {
        let inputs = nodes[key]?["inputs"] as? Object
        key = try resolve(inputs?[part], depth: depth + 1)
      }
      return key
    }
    for (key, node) in nodes {
      let inputs = node["inputs"] as? Object ?? [:]
      graph[key] = try inputs.keys.sorted().map { name in
        let follows = (inputs[name] as? [String])?.joined(separator: "/")
        return Edge(id: name, target: try resolve(inputs[name]), follows: follows)
      }
      if let locked = node["locked"] as? Object {
        if let seconds = locked["lastModified"] as? Int64 {
          modified[key] = Date(timeIntervalSince1970: Double(seconds))
        }
        pins[key] = (locked["rev"] as? String) ?? (locked["narHash"] as? String) ?? "Local"
        let source = (locked["repo"] as? String) ?? (locked["url"] as? String) ?? key
        if source.lowercased().contains("nixpkgs") || key.hasPrefix("nixpkgs") {
          nixpkgs.append(key)
        }
      }
    }
    self.links = graph
    self.modified = modified
    self.pins = pins
    self.nixpkgs = nixpkgs.sorted()
  }
}
