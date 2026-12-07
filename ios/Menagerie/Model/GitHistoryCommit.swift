import FleetKit

/// History commits feed the vendored Xit layout directly, as on the Mac.
extension GitHistory.Commit: HistoryCommit {
  var parentOIDs: [String] { parents }
}
