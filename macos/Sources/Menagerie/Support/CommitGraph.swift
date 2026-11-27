import MenagerieCore

/// Lanes for drawing a commit graph one row at a time, newest commit first.
/// Each row says which lane holds its commit's dot and which lines cross the row.
struct CommitGraph: Equatable {
  struct Row: Equatable {
    /// The lane holding this commit's dot.
    var lane: Int
    /// A child above continues into the dot.
    var fromAbove = false
    /// The first parent continues below in the same lane.
    var toBelow = false
    /// Other lanes whose children also land on this commit, joining the dot.
    var joins: [Int] = []
    /// Lanes that further parents branch out to, below the dot.
    var forks: [Int] = []
    /// Lanes that pass straight through this row.
    var through: [Int] = []
  }
  var rows: [Row]
  /// The most lanes any row uses, for the graph column's width.
  var width: Int
  init(_ commits: [GitHistory.Commit]) {
    var lanes: [String?] = []
    var rows: [Row] = []
    var width = 1
    func free() -> Int {
      if let index = lanes.firstIndex(where: { $0 == nil }) { return index }
      lanes.append(nil)
      return lanes.count - 1
    }
    for commit in commits {
      let expecting = lanes.indices.filter { lanes[$0] == commit.hash }
      let lane = expecting.first ?? free()
      var row = Row(lane: lane, fromAbove: !expecting.isEmpty)
      row.joins = Array(expecting.dropFirst())
      for index in row.joins { lanes[index] = nil }
      row.through = lanes.indices.filter { $0 != lane && lanes[$0] != nil }
      lanes[lane] = commit.parents.first
      row.toBelow = commit.parents.first != nil
      for parent in commit.parents.dropFirst() {
        if let existing = lanes.firstIndex(of: parent) {
          row.forks.append(existing)
        } else {
          let index = free()
          lanes[index] = parent
          row.forks.append(index)
        }
      }
      width = max(width, lanes.count)
      while lanes.last.map({ $0 == nil }) == true { lanes.removeLast() }
      rows.append(row)
    }
    self.rows = rows
    self.width = width
  }
}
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
