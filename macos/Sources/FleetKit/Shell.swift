import Foundation

/// Quotes `text` as one word for a POSIX shell.
public func shellQuote(_ text: String) -> String {
  "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
}
public func shellPath(_ path: String) -> String {
  path.hasPrefix("~/") ? "~/" + shellQuote(String(path.dropFirst(2))) : shellQuote(path)
}
