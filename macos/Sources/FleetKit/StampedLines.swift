import Foundation

/// Reads a rebuild's log on another machine. A log that opens with
/// `menagerie-timed 1` has each line after it written as `<time> <line>`, the
/// time on that machine's clock; a log from before stamping is plain text.
/// awk's `srand` gives the time in whole seconds in most awks, but mawk gives
/// it in nanoseconds, so a time too large for seconds is scaled down to them.
public struct StampedLines: Sendable {
  public enum Piece: Equatable, Sendable {
    case text(String)
    case line(String, Date)
  }
  public static let header = "menagerie-timed 1"
  private enum Mode { case unknown, stamped, plain }
  private var mode = Mode.unknown
  private var pending = ""
  public init() {}
  public mutating func feed(_ text: String) -> [Piece] {
    if mode == .plain { return text.isEmpty ? [] : [.text(text)] }
    pending += text
    if mode == .unknown {
      if let newline = pending.firstIndex(of: "\n") {
        mode = pending[..<newline] == Self.header ? .stamped : .plain
        if mode == .stamped { pending.removeSubrange(...newline) }
      } else if !(Self.header + "\n").hasPrefix(pending) {
        mode = .plain
      }
      if mode == .plain {
        defer { pending = "" }
        return pending.isEmpty ? [] : [.text(pending)]
      }
      if mode == .unknown { return [] }
    }
    var pieces: [Piece] = []
    while let newline = pending.firstIndex(of: "\n") {
      pieces.append(Self.piece(pending[..<newline]))
      pending.removeSubrange(...newline)
    }
    return pieces
  }
  /// What is left without a newline, as the log ends.
  public mutating func finish() -> [Piece] {
    defer { pending = "" }
    guard !pending.isEmpty else { return [] }
    return mode == .stamped ? [Self.piece(Substring(pending))] : [.text(pending)]
  }
  private static func piece(_ line: Substring) -> Piece {
    guard let space = line.firstIndex(of: " "), let stamp = Double(line[..<space]) else {
      return .text(line + "\n")
    }
    let rest = String(line[line.index(after: space)...])
    guard let time = time(stamp) else { return .text(rest + "\n") }
    return .line(rest, time)
  }
  /// Seconds since 1970 between 2001 and 2286, from seconds or a thousand,
  /// million or billion times finer; anything else is no time at all.
  static func time(_ stamp: Double) -> Date? {
    for scale in [1.0, 1e3, 1e6, 1e9] where (1e9..<1e10).contains(stamp / scale) {
      return Date(timeIntervalSince1970: stamp / scale)
    }
    return nil
  }
}
