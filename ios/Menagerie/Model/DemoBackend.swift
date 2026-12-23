import FleetKit
import Foundation
import ScreenKit

/// The made-up fleet: reports from `DemoFleet`, and rebuilds that print a
/// scripted log and then change what the demo's machines run.
@MainActor final class DemoBackend: FleetBackend {
  private var demo = DemoFleet()
  /// When each machine's disk scan started.
  private var scans: [String: Date] = [:]
  private let studio = DemoScreenServer(machine: "studio")

  func loadFleet() async throws -> Fleet { DemoFleet.fleet }

  func poll(_ fleet: Fleet, known: [String: LiveReport]) async -> PollResult {
    let snapshot = demo.snapshot()
    var result = PollResult()
    result.observations = snapshot.reports
    result.health = snapshot.health
    return result
  }

  func history(_ fleet: Fleet, reports: [String: LiveReport]) async throws -> RemoteHistory.Result {
    let commits = DemoFleet.commits.map {
      GitHistory.Commit(hash: $0.rev, parents: $0.parentOIDs, subject: $0.subject, date: $0.date)
    }
    return RemoteHistory.Result(
      history: GitHistory(commits: commits, branch: "main", upstream: DemoFleet.tip, head: nil),
      drift: demo.snapshot().drift)
  }

  func run(_ job: SyncJob, fleet: Fleet) async {
    let name = job.machine
    guard let preset = fleet.machines[name]?.sync?.preset else { return }
    let target: String? =
      switch job.action {
      case .sync: DemoFleet.tip
      case .build(let rev): rev
      case .rollback: nil
      }
    let commit = { (rev: String) in DemoFleet.commits.first { $0.rev == rev } }
    let lines = DemoLog.lines(
      for: job.action, machine: name, preset: preset,
      from: demo.build(name).flatMap { commit($0.rev) }, to: target.flatMap(commit),
      generation: demo.generations[name]?.last?.generation ?? 0)
    for line in lines {
      try? await Task.sleep(for: .seconds(line.delay))
      if job.stopping {
        job.append("Cancelled\n")
        job.finish(.cancelled)
        return
      }
      job.append(line.text + "\n")
    }
    switch job.action {
    case .sync, .build: if let target { demo.switchTo(name, rev: target) }
    case .rollback(let generation): demo.rollBack(name, to: generation)
    }
    job.finish(.succeeded)
  }

  func cancel(_ job: SyncJob, fleet: Fleet) async { job.stopping = true }

  func resumable(_ fleet: Fleet) -> [SyncJob] { [] }

  func disk(_ name: String, fleet: Fleet, scan: Bool) async throws -> DiskReport {
    if name == "voyager" { throw FleetError("Could not connect to the server.") }
    let now = Date.now
    if scan, scans[name].map({ now.timeIntervalSince($0) >= DemoDisk.duration }) ?? true {
      scans[name] = now
    }
    return try DemoDisk.report(name, started: scans[name], now: now)
  }

  func screen(_ name: String, fleet: Fleet) async -> SharedScreen? {
    guard name == "studio", let address = await studio?.address() else { return nil }
    return SharedScreen(address: address, account: ScreenCredentials(user: "", password: ""))
  }
}
