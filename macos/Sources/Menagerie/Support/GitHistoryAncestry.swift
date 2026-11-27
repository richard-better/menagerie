import MenagerieCore

extension GitHistory {
  /// The loaded commits reachable from `tip`, including it.
  func ancestors(of tip: String?) -> Set<String> {
    guard let tip else { return [] }
    let parents = Dictionary(commits.map { ($0.hash, $0.parents) }, uniquingKeysWith: { a, _ in a })
    var seen: Set<String> = []
    var stack = [tip]
    while let hash = stack.popLast() {
      guard parents[hash] != nil, seen.insert(hash).inserted else { continue }
      stack.append(contentsOf: parents[hash] ?? [])
    }
    return seen
  }
  /// Commits on the upstream branch that a machine at `revision` was not built
  /// from. Empty when either end is unknown.
  func missing(from revision: String?) -> Set<String> {
    guard let revision, commits.contains(where: { $0.hash == revision }) else { return [] }
    return ancestors(of: upstream).subtracting(ancestors(of: revision))
  }
}
