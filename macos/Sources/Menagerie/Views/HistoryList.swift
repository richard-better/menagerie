import MenagerieCore
import SwiftUI

/// The rows of the commit graph, newest first.
struct HistoryList: View {
  var history: GitHistory
  var model: Model
  var body: some View {
    let graph = CommitGraph(history.commits)
    let missing = history.missing(from: model.revision(model.selected))
    let machines = machinesByCommit
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(Array(zip(history.commits, graph.rows)), id: \.0.hash) { commit, row in
          HistoryRow(
            commit: commit, row: row, lanes: graph.width,
            refs: refs(for: commit, machines: machines[commit.hash] ?? []),
            missing: missing.contains(commit.hash))
        }
      }
      .padding(.vertical, 8)
    }
  }
  /// Machine names keyed by the commit each was built from, in fleet order.
  private var machinesByCommit: [String: [String]] {
    var result: [String: [String]] = [:]
    for name in model.fleet?.order ?? [] {
      if let rev = model.revision(name) { result[rev, default: []].append(name) }
    }
    return result
  }
  private func refs(for commit: GitHistory.Commit, machines: [String]) -> [RefBadge.Kind] {
    var refs: [RefBadge.Kind] = []
    if commit.hash == history.head { refs.append(.checkout(history.branch)) }
    if commit.hash == history.upstream { refs.append(.upstream("origin/\(history.branch)")) }
    for name in machines {
      if let machine = model.fleet?.machines[name] {
        refs.append(.machine(name, machine, selected: name == model.selected))
      }
    }
    return refs
  }
}
