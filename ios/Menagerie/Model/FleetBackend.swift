import FleetKit
import Foundation

/// Where the store's fleet comes from and how its rebuilds run: the machines
/// themselves (`LiveBackend`) or the made-up fleet (`DemoBackend`).
@MainActor protocol FleetBackend: AnyObject {
  /// The fleet file, read again.
  func loadFleet() async throws -> Fleet
  /// Each agent's report and each service's health.
  func poll(_ fleet: Fleet, known: [String: LiveReport]) async -> PollResult
  /// The configuration repo's history and each machine commit's drift.
  func history(_ fleet: Fleet, reports: [String: LiveReport]) async throws -> RemoteHistory.Result
  /// Runs `job` to its end, writing its log and state into it.
  func run(_ job: SyncJob, fleet: Fleet) async
  /// Asks the machine to stop `job`; the run ends when it has.
  func cancel(_ job: SyncJob, fleet: Fleet) async
  /// Jobs a previous launch started and did not see end, to follow again.
  func resumable(_ fleet: Fleet) -> [SyncJob]
  /// What fills `name`'s disk, as its agent last scanned it; `scan` starts a
  /// new scan unless one runs.
  func disk(_ name: String, fleet: Fleet, scan: Bool) async throws -> DiskReport
  /// The choices the owner has turned on; `fresh` asks their Mac first.
  func choices(fresh: Bool) async -> [ChoicePlugin]
  /// Asks the plugin's machine what there is to choose, or to change it.
  func ask(_ request: ChoiceRequest, _ plugin: ChoicePlugin, fleet: Fleet) async throws
    -> ChoiceList
  /// This iPhone's addresses on the tailnet.
  func ownAddresses() -> [String]
  /// The screen `name` shares, if it shares one now.
  func screen(_ name: String, fleet: Fleet) async -> SharedScreen?
}
