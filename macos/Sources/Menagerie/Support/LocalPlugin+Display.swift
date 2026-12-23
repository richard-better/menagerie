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
  /// The same with each setting by the name its owner sees, set apart from what
  /// is there word for word, since the plugin chose that name.
  var commandsWithLabels: AttributedString {
    var text = AttributedString(commandText)
    for setting in settings {
      var name = AttributedString("‹\(setting.label)›")
      name.foregroundColor = Palette.muted
      name.inlinePresentationIntent = .emphasized
      while let place = text.range(of: "{settings.\(setting.name)}") {
        text.replaceSubrange(place, with: name)
      }
    }
    return text
  }
  /// Shown in Finder, never opened: a folder can be made to run when opened.
  func showInFinder() {
    NSWorkspace.shared.activateFileViewerSelecting([
      URL(fileURLWithPath: LocalPlugins.folder + "/" + id)
    ])
  }
}
