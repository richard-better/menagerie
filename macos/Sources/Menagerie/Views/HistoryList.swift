import MenagerieCore
import SwiftUI

/// The rows of the commit graph, newest first.
struct HistoryList: View {
  var history: GitHistory
  var model: Model
  var body: some View {
    let graph = CommitHistory(history.commits)
    let columns = graph.entries.map(\.columns).max() ?? 1
    let missing = history.missing(from: model.revision(model.selected))
    let machines = machinesByCommit
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(graph.entries, id: \.commit.hash) { entry in
          HistoryRow(
            entry: entry, columns: columns,
            refs: refs(for: entry.commit, machines: machines[entry.commit.hash] ?? []),
            missing: missing.contains(entry.commit.hash))
        }
      }
      .padding(.vertical, 8)
    }
    // Newest first: open at the top and stay there as polls refresh the list.
    .defaultScrollAnchor(.top)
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
