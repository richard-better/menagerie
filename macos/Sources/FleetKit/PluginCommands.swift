import Foundation

/// A plugin's commands as a shell runs them, for a sync and for a choice.
enum PluginCommands {
  /// The commands as lines of a shell script, `values` being shell words.
  static func shell(
    _ steps: [[String]], of id: String, scripts: [String: String], settings: [String: String],
    values: [String: String], root: Bool = false
  ) throws -> String {
    let values = settings.reduce(into: values) { $0["settings." + $1.key] = shellQuote($1.value) }
    return try steps.map { step in
      var words = step.map { word in
        word.isEmpty ? "''" : fill(word, values, text: quoted)
      }
      if step[0].hasPrefix("./") {
        guard let script = scripts[step[0]] else {
          throw FleetError("\(id) has no script \(step[0])")
        }
        words.replaceSubrange(0...0, with: ["sh -c", shellQuote(script), words[0]])
      }
      return (root ? "sudo -n " : "") + words.joined(separator: " ")
    }.joined(separator: " || exit 1\n")
  }
  /// `word` with each `{name}` that has a value replaced, and the text between
  /// them passed through `text`.
  static func fill(
    _ word: String, _ values: [String: String], text: (String) -> String = { $0 }
  ) -> String {
    var filled = ""
    var plain = ""
    var rest = Substring(word)
    while let character = rest.first {
      if character == "{", let end = rest.firstIndex(of: "}"),
        let value = values[String(rest[rest.index(after: rest.startIndex)..<end])]
      {
        if !plain.isEmpty { filled += text(plain) }
        plain = ""
        filled += value
        rest = rest[rest.index(after: end)...]
      } else {
        plain.append(character)
        rest.removeFirst()
      }
    }
    return plain.isEmpty ? filled : filled + text(plain)
  }
  /// Plain words stay as they are, which keeps the script readable.
  private static func quoted(_ text: String) -> String {
    text.wholeMatch(of: /[A-Za-z0-9_.\/:@%+,=-]+/) == nil ? shellQuote(text) : text
  }
}
