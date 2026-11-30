import FleetKit
import Foundation
import Observation

/// The fleet as the app shows it. In the demo it reads a made-up fleet; with
/// real agents, `refresh` would poll each agent's `/status` and the jobs would
/// start the Mac app's remote rebuild script over SSH.
@MainActor @Observable final class FleetStore {
  private(set) var snapshot: FleetSnapshot
  private(set) var jobs: [String: SyncJob] = [:]
  private var demo: DemoFleet
  init() {
    let demo = DemoFleet()
    snapshot = demo.snapshot()
    self.demo = demo
  }

  var fleet: Fleet { snapshot.fleet }
  func status(_ name: String) -> MachineStatus { snapshot.status(name) }
  func report(_ name: String) -> AgentStatus? { snapshot.reports[name]?.report }
  func health(_ name: String, service index: Int) -> String? { snapshot.health["\(name)/\(index)"] }

  func refresh() { snapshot = demo.snapshot() }

  /// The configuration repo's graph, laid out once: the demo's history does
  /// not change.
  @ObservationIgnored let graph = CommitHistory(DemoFleet.commits)
  /// How many lanes the graph needs.
  @ObservationIgnored lazy var lanes: UInt =
    graph.entries.map { entry in
      entry.lines.flatMap { [$0.childIndex, $0.parentIndex].compactMap { $0 } }
        .reduce(entry.dotOffset ?? 0, max) + 1
    }.max() ?? 1

  /// The graph's rows as `name` sees them: which commits it built, which it
  /// runs and is missing, and which other machines run each commit.
  func history(_ name: String) -> [HistoryItem] {
    let builds = demo.generations[name] ?? []
    let running = demo.build(name)
    let missing = running.map { DemoFleet.missing(from: $0.rev) } ?? []
    let others = fleet.order.filter { $0 != name && status($0).online }
    return graph.entries.map { entry in
      let rev = entry.commit.rev
      return HistoryItem(
        entry: entry, generation: builds.last { $0.rev == rev }?.generation,
        running: running?.rev == rev, missing: missing.contains(rev), tip: rev == DemoFleet.tip,
        machines: others.filter { demo.build($0)?.rev == rev })
    }
  }
  func runningGeneration(_ name: String) -> UInt64? { demo.running[name] }

  @discardableResult func run(_ action: SyncJob.Action, on name: String) -> SyncJob? {
    guard jobs[name]?.running != true, let preset = fleet.machines[name]?.sync?.preset else {
      return jobs[name]
    }
    let job = SyncJob(machine: name, action: action)
    let target: String? =
      switch action {
      case .sync: DemoFleet.tip
      case .build(let rev): rev
      case .rollBack: nil
      }
    let commit = { (rev: String) in DemoFleet.commits.first { $0.rev == rev } }
    let lines = DemoLog.lines(
      for: action, machine: name, preset: preset,
      from: demo.build(name).flatMap { commit($0.rev) }, to: target.flatMap(commit),
      generation: demo.generations[name]?.last?.generation ?? 0)
    jobs[name] = job
    job.task = Task { [weak self, job] in
      for line in lines {
        try? await Task.sleep(for: .seconds(line.delay))
        guard !Task.isCancelled else {
          job.lines.append("Cancelled")
          job.state = .cancelled
          return
        }
        job.lines.append(line.text)
      }
      guard let self else { return }
      switch action {
      case .sync, .build: if let target { demo.switchTo(name, rev: target) }
      case .rollBack(let generation): demo.rollBack(name, to: generation)
      }
      job.state = .succeeded
      refresh()
    }
    return job
  }
  func cancel(_ name: String) { jobs[name]?.task?.cancel() }
}
