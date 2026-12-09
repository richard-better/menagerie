import FleetKit

/// What the app knows of one machine's disk scan.
struct DiskState {
  /// The agent's last answer.
  var report: DiskReport?
  /// Why the agent could not be asked, until it next answers.
  var error: String?
}
