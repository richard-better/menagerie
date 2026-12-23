import AppKit
import MenagerieCore
import SwiftUI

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
  /// The same with each setting by the name its owner sees and its value, set apart from what
  /// is there word for word, since the plugin chose that name. What is put in is
  /// not looked into again, and cannot close its own marks.
  var commandsWithLabels: AttributedString {
    var shown = AttributedString()
    var rest = Substring(commandText)
    while let match = rest.firstMatch(of: /\{settings\.([a-z0-9-]+)\}/) {
      shown += AttributedString(rest[..<match.range.lowerBound])
      if let setting = settings.first(where: { $0.name == match.1 }) {
        let value = values[setting.name].map {
          ": " + (setting.kind == .folder ? ($0 as NSString).abbreviatingWithTildeInPath : $0)
        }
        let label = (setting.label + (value ?? "")).filter { !"‹›{}".contains($0) }
        var name = AttributedString("‹\(label)›")
        name.foregroundColor = Palette.muted
        name.inlinePresentationIntent = .emphasized
        shown += name
      } else {
        shown += AttributedString(match.0)
      }
      rest = rest[match.range.upperBound...]
    }
    return shown + AttributedString(rest)
  }
  /// Shown in Finder, never opened: a folder can be made to run when opened.
  func showInFinder() {
    NSWorkspace.shared.activateFileViewerSelecting([
      URL(fileURLWithPath: LocalPlugins.folder + "/" + id)
    ])
  }
  /// Where its files are, to read.
  var folder: String {
    ((LocalPlugins.folder + "/" + id) as NSString).abbreviatingWithTildeInPath
  }
}
