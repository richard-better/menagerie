import MenagerieCore

/// History commits feed the vendored Xit layout directly.
extension GitHistory.Commit: HistoryCommit {
  var parentOIDs: [String] { parents }
}
