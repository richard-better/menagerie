import Foundation

/// Quotes `text` as one word for a POSIX shell.
public func shellQuote(_ text: String) -> String {
  "'" + replacing("'", in: text, with: "'\\''") + "'"
}
/// Replaces every `scalar`, whatever follows it. To Swift an apostrophe with an
/// accent on it is another character, which its own search passes over; to what
/// reads the text it is still an apostrophe.
package func replacing(_ scalar: Unicode.Scalar, in text: String, with other: String) -> String {
  var replaced = String.UnicodeScalarView()
  for next in text.unicodeScalars {
    if next == scalar {
      replaced.append(contentsOf: other.unicodeScalars)
    } else {
      replaced.append(next)
    }
  }
  return String(replaced)
}
public func shellPath(_ path: String) -> String {
  path.hasPrefix("~/") ? "~/" + shellQuote(String(path.dropFirst(2))) : shellQuote(path)
}
