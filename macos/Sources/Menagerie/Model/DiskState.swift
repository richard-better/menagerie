import MenagerieCore

/// What the window knows of one machine's disk scan.
struct DiskState {
  /// The agent's last answer.
  var report: DiskReport?
  /// Why the agent could not be asked, until it next answers.
  var error: String?
  /// The directory on show, as names from the scan's root down.
  var path: [String] = []
}
