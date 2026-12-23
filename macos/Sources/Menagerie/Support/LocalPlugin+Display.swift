import AppKit
import MenagerieCore
import SwiftUI

extension LocalPlugin {
  private var commands: [[String]] {
    [run].compactMap(\.self) + (sync?.apply ?? []) + [choice?.list, choice?.set].compactMap(\.self)
  }
  /// Every command it can run, a line each, with their words told apart.
  var commandText: String {
    commands.map { $0.map(Self.quoted).joined(separator: " ") }.joined(separator: "\n")
  }
  /// The same as they run now, with what is set filled in and set in bold. What
  /// is put in is not looked into again.
  var commandsAsSet: AttributedString {
    var shown = AttributedString()
    for (line, command) in commands.enumerated() {
      if line > 0 { shown += AttributedString("\n") }
      for (place, word) in command.enumerated() {
        if place > 0 { shown += AttributedString(" ") }
        let filled = word.replacing(/\{settings\.([a-z0-9-]+)\}/) {
          values[String($0.1)] ?? String($0.0)
        }
        var text = AttributedString(Self.quoted(filled))
        if filled != word { text.inlinePresentationIntent = .stronglyEmphasized }
        shown += text
      }
    }
    return shown
  }
  private static func quoted(_ word: String) -> String {
    word.wholeMatch(of: /[A-Za-z0-9_.\/:@%+,={}-]+/) == nil ? shellQuote(word) : word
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
