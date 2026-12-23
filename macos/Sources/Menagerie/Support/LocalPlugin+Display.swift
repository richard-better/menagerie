import AppKit
import MenagerieCore

extension LocalPlugin {
  /// Every command it can run, a line each, with their words told apart.
  var commandText: String {
    ([run].compactMap(\.self) + (sync?.apply ?? [])
      + [choice?.list, choice?.set].compactMap(\.self))
      .map { words in
        words.map { word in
          word.wholeMatch(of: /[A-Za-z0-9_.\/:@%+,={}-]+/) == nil ? shellQuote(word) : word
        }.joined(separator: " ")
      }.joined(separator: "\n")
  }
  /// Shown in Finder, never opened: a folder can be made to run when opened.
  func showInFinder() {
    NSWorkspace.shared.activateFileViewerSelecting([
      URL(fileURLWithPath: LocalPlugins.folder + "/" + id)
    ])
  }
}
