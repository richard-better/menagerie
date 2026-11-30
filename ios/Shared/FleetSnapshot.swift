import FleetKit
import Foundation

/// What the app knows about the fleet at one moment: the fleet file, each
/// agent's last report, how far each built commit is from the branch, and
/// service health keyed `"<machine>/<service index>"`, as on the Mac.
struct FleetSnapshot: Sendable {
  var fleet: Fleet
  var reports: [String: LiveReport]
  var drift: [String: Counts]
  var health: [String: String]
  /// Subjects of the configuration repo's commits, by hash.
  var subjects: [String: String]
  var taken: Date
  func status(_ name: String) -> MachineStatus {
    guard let machine = fleet.machines[name] else { return .noAgent }
    return (reports[name] ?? LiveReport()).status(machine: machine, drift: drift, now: taken)
  }
  /// Whether anything is wrong: a machine offline or a service down. Drift is
  /// not a problem, only work to do.
  func hasProblem(_ name: String) -> Bool {
    let services = fleet.machines[name]?.services.indices ?? 0..<0
    return status(name) == .offline
      || services.contains { health["\(name)/\($0)"].map(serviceIsDown) ?? false }
  }
}
