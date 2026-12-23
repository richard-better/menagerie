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
    let generations = generationsByCommit
    let onBranch = history.ancestors(of: history.upstream)
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(graph.entries, id: \.commit.hash) { entry in
          HistoryRow(
            entry: entry, columns: columns,
            refs: refs(for: entry.commit, machines: machines[entry.commit.hash] ?? [])
              + marks(generations[entry.commit.hash] ?? []),
            missing: missing.contains(entry.commit.hash),
            action: action(
              for: entry.commit.hash, generations: generations[entry.commit.hash] ?? [],
              onBranch: onBranch.contains(entry.commit.hash)),
            enabled: model.canDeploySelected,
            perform: { model.request($0, on: model.selected) },
            trace: trace(generations[entry.commit.hash] ?? []),
            showTrace: model.showTrace)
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
  /// The selected machine's generations, newest first, keyed by the commit
  /// each was built from.
  private var generationsByCommit: [String: [UInt64]] {
    var result: [String: [UInt64]] = [:]
    for generation in model.generations(model.selected).reversed() {
      result[generation.rev, default: []].append(generation.number)
    }
    return result
  }
  /// The newest generation a commit built; older ones built the same thing.
  private func marks(_ generations: [UInt64]) -> [RefBadge.Kind] {
    guard let newest = generations.first else { return [] }
    let running = model.runningGeneration(model.selected).flatMap {
      generations.contains($0) ? $0 : nil
    }
    let number = running ?? newest
    return [
      .generation(
        number, machine: model.selected, running: running != nil,
        took: model.buildTrace(model.selected, generation: number)?.duration)
    ]
  }
  /// The saved trace of the newest of a commit's generations the app built.
  private func trace(_ generations: [UInt64]) -> TraceStore.Record.ID? {
    generations.lazy.compactMap { model.buildTrace(model.selected, generation: $0)?.id }.first
  }
  /// Back to a generation the commit built when the machine has one, and
  /// otherwise a build of it, for commits on the branch the machine can fetch.
  private func action(for hash: String, generations: [UInt64], onBranch: Bool)
    -> HistoryRow.Action?
  {
    let name = model.selected
    guard hash != model.revision(name) else { return nil }
    if let number = generations.first, model.canChange(name, to: .rollback(to: number)) {
      let back = model.runningGeneration(name).map { number < $0 } ?? true
      return HistoryRow.Action(
        action: .rollback(to: number), title: back ? "Roll Back" : "Switch",
        menuTitle: "\(back ? "Roll Back" : "Switch") to Generation \(number)",
        help: "Switch \(name) to generation \(number), built from this commit, without building")
    }
    guard onBranch, model.canChange(name, to: .build(commit: hash)) else { return nil }
    return HistoryRow.Action(
      action: .build(commit: hash), title: "Build", menuTitle: "Build and Switch to This Commit",
      help: "Build this commit and switch \(name) to it")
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
