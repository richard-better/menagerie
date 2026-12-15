import Foundation

public struct NixStore: Sendable {
  public let current: UInt64?
  public let dates: [UInt64: Date]
  public let generations: [UInt64]
  public let total: Int64
  public let dead: Int64
  public let active: Int64
  public let older: Int64
  private let holdings: [Set<UInt64>: Int64]

  public func additional(removing selected: Set<UInt64>) -> Int64 {
    holdings.reduce(0) { $0 + ($1.key.isSubset(of: selected) ? $1.value : 0) }
  }

  init(_ data: Data) throws {
    let parts = data.split(separator: 0, maxSplits: 4, omittingEmptySubsequences: false)
    guard parts.count == 5 else { throw FleetError("Incomplete Nix store scan.") }
    let header = String(decoding: parts[0], as: UTF8.self).components(separatedBy: "\n")
    guard header.count >= 4 else { throw FleetError("Missing profile information.") }
    let prefix = header[0] + "-"
    let current = UInt64(header[1].split(separator: "-").dropLast().last ?? "")
    self.current = current
    var dates = [UInt64: Date]()
    for row in header.dropFirst(3) {
      let fields = row.split(separator: " ", maxSplits: 1)
      guard fields.count == 2, let seconds = Int64(fields[0]),
        fields[1].hasPrefix(prefix), fields[1].hasSuffix("-link"),
        let id = UInt64(fields[1].dropFirst(prefix.count).dropLast(5))
      else { continue }
      dates[id] = Date(timeIntervalSince1970: Double(seconds))
    }
    self.dates = dates
    var roots = [UInt64: String]()
    var permanent = Set<String>()
    for line in String(decoding: parts[1], as: UTF8.self).components(separatedBy: "\n") {
      guard let split = line.range(of: " -> ", options: .backwards) else { continue }
      let key = String(line[..<split.lowerBound])
      let target = String(line[split.upperBound...])
      if key.hasPrefix(prefix), key.hasSuffix("-link"),
        let id = UInt64(key.dropFirst(prefix.count).dropLast(5))
      {
        roots[id] = target
      } else {
        permanent.insert(target)
      }
    }
    let dead = Set(
      String(decoding: parts[2], as: UTF8.self).split(separator: "\n").map(String.init))
    let settings = String(decoding: parts[3], as: UTF8.self)
    let graph = try StoreInfo.decode(parts[4])
    let keepOutputs = settings.contains("keep-outputs = true")
    let keepDerivations = settings.contains("keep-derivations = true")
    var edges = graph.mapValues(\.references)
    for (path, info) in graph {
      guard let drv = info.deriver, graph[drv] != nil else { continue }
      if keepOutputs { edges[drv, default: []].append(path) }
      if keepDerivations { edges[path, default: []].append(drv) }
    }
    func reachable(_ start: Set<String>, excluding: Set<String> = []) -> Set<String> {
      var pending = Array(start)
      var seen = Set<String>()
      while let key = pending.popLast() {
        guard !excluding.contains(key), seen.insert(key).inserted else { continue }
        pending.append(contentsOf: edges[key] ?? [])
      }
      return seen
    }
    let running = reachable(Set([current.flatMap { roots[$0] }, header[2]].compactMap { $0 }))
    let fixed = reachable(permanent).union(running).union(dead)
    var owners = [String: Set<UInt64>]()
    for (number, root) in roots where number != current {
      for path in reachable([root], excluding: fixed) {
        owners[path, default: []].insert(number)
      }
    }
    var total: Int64 = 0
    var active: Int64 = 0
    var garbage: Int64 = 0
    var holdings = [Set<UInt64>: Int64]()
    for (path, info) in graph {
      guard info.narSize >= 0, info.narSize <= Int64.max - total else {
        throw FleetError("Invalid store size.")
      }
      total += info.narSize
      if dead.contains(path) {
        garbage += info.narSize
      } else if running.contains(path) {
        active += info.narSize
      } else if let ids = owners[path] {
        holdings[ids, default: 0] += info.narSize
      }
    }
    self.total = total
    self.active = active
    self.dead = garbage
    self.holdings = holdings
    self.older = holdings.values.reduce(0, +)
    generations = roots.keys.sorted(by: >)
  }
}

extension NixProfile {
  public func store(cancel: Cancellation) throws -> NixStore {
    let running =
      home ? "$HOME/.local/state/home-manager/gcroots/current-home" : "/run/current-system"
    let output = try run(
      """
      echo "$profile"
      readlink "$profile" || echo unknown
      readlink "\(running)" || echo unknown
      if stat -c '%Y' "$profile" >/dev/null 2>&1; then
        stat -c '%Y %n' "$profile"-[0-9]*-link 2>/dev/null || :
      else
        stat -f '%m %N' "$profile"-[0-9]*-link 2>/dev/null || :
      fi
      printf '\\000'
      nix-store --gc --print-roots
      printf '\\000'
      nix-store --gc --print-dead
      printf '\\000'
      nix --extra-experimental-features nix-command config show | grep -E '^keep-(outputs|derivations) = '
      printf '\\000'
      exec nix --extra-experimental-features nix-command path-info --all --json
      """, cancel: cancel, timeout: 180)
    return try NixStore(output)
  }
}
