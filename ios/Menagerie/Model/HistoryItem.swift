import FleetKit

/// One commit in a machine's history: its place in the graph and what it means
/// for the machine.
struct HistoryItem: Identifiable {
  var entry: CommitEntry<GitHistory.Commit>
  /// The generation the machine built from this commit, if any.
  var generation: UInt64?
  var running: Bool
  /// On the branch but not in what the machine runs.
  var missing: Bool
  /// The branch's tip.
  var tip: Bool
  /// Other machines that run this commit.
  var machines: [String]
  var commit: GitHistory.Commit { entry.commit }
  var id: String { commit.hash }
}
