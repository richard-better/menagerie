import Foundation

/// The union of two closures. A path shared by both counts once in each.
public struct NixComparison: Sendable {
  public struct Entry: Identifiable, Sendable {
    public let id: String
    public let size: Int64
    public let change: Change
    public var name: String { Self.name(of: id) }
    public static func name(of path: String) -> String {
      let component = path.dropFirst("/nix/store/".count)
      return String(component.split(separator: "-", maxSplits: 1).last ?? component)
    }
  }
  public enum Change: Sendable { case added, removed, shared }
  public let entries: [Entry]
  public let packages: [PackageChange]
  public let beforeSize: Int64
  public let afterSize: Int64
  private let before: [String: String]
  private let after: [String: String]

  /// Breadth-first traversal records one shortest chain even with cycles and shared inputs.
  public func chain(to entry: Entry) -> [String] {
    let parents = entry.change == .removed ? before : after
    var path = [entry.id]
    while let last = path.last, let parent = parents[last], !parent.isEmpty { path.append(parent) }
    return path.reversed()
  }

  private let references: [String: [String]]
  private let referrers: [String: [String]]

  public func neighbors(of path: String, reverse: Bool, older: Bool) -> [String] {
    let membership = older ? before : after
    return ((reverse ? referrers : references)[path] ?? []).filter {
      $0 != path && membership[$0] != nil
    }.sorted { Entry.name(of: $0) < Entry.name(of: $1) }
  }

  init(_ data: Data) throws {
    let parts = data.split(separator: 10, maxSplits: 2)
    guard parts.count == 3 else { throw FleetError("Missing Nix profile paths.") }
    let graph = try StoreInfo.decode(parts[2])
    references = graph.mapValues(\.references)
    var inverse: [String: [String]] = [:]
    for (path, info) in graph {
      for ref in info.references { inverse[ref, default: []].append(path) }
    }
    referrers = inverse
    func walk(_ root: Data) throws -> ([String: String], Int64) {
      let start = String(decoding: root, as: UTF8.self)
      var queue = [start]
      var parents = [start: ""]
      var total: Int64 = 0
      var index = 0
      while index < queue.count {
        let path = queue[index]
        index += 1
        guard let info = graph[path], path.hasPrefix("/nix/store/"), info.narSize >= 0,
          info.narSize <= Int64.max - total
        else { throw FleetError("Invalid or incomplete Nix closure.") }
        total += info.narSize
        for ref in info.references where parents[ref] == nil {
          parents[ref] = path
          queue.append(ref)
        }
      }
      return (parents, total)
    }
    let (old, oldSize) = try walk(parts[0])
    let (new, newSize) = try walk(parts[1])
    before = old
    after = new
    beforeSize = oldSize
    afterSize = newSize
    entries = Set(old.keys).union(new.keys).map { path in
      Entry(
        id: path, size: graph[path]!.narSize,
        change: old[path] == nil ? .added : new[path] == nil ? .removed : .shared)
    }.sorted { $0.size == $1.size ? $0.id < $1.id : $0.size > $1.size }
    packages = PackageChange.changes(entries)
  }
}
