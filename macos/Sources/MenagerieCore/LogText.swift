/// A command's output as the text a log shows: escape sequences dropped, and a
/// line that a carriage return rewrote replaced, as a terminal would show it.
/// Chunks may split a sequence anywhere.
public struct LogText: Sendable {
  private enum State: Sendable { case ground, escape, charset, control, string, stringEscape }
  private var state = State.ground
  /// A carriage return awaits the next character: a line feed ends the line,
  /// anything else starts it over.
  private var returned = false
  public private(set) var text = ""
  public init() {}
  public mutating func append(_ chunk: String) {
    var scalars = String.UnicodeScalarView()
    swap(&scalars, &text.unicodeScalars)
    for scalar in chunk.unicodeScalars {
      switch state {
      case .ground:
        switch scalar {
        case "\u{1b}": state = .escape
        case "\r": returned = true
        case "\n":
          returned = false
          scalars.append(scalar)
        case "\t": write(scalar, to: &scalars)
        default: if scalar.value >= 0x20 && scalar.value != 0x7f { write(scalar, to: &scalars) }
        }
      case .escape:
        switch scalar {
        case "[": state = .control
        case "]", "P", "_", "^", "X": state = .string
        case "(", ")", "*", "+": state = .charset
        default: state = .ground
        }
      case .charset: state = .ground
      case .control: if (0x40...0x7e).contains(scalar.value) { state = .ground }
      case .string:
        if scalar == "\u{07}" {
          state = .ground
        } else if scalar == "\u{1b}" {
          state = .stringEscape
        }
      case .stringEscape: state = .ground
      }
    }
    swap(&scalars, &text.unicodeScalars)
    if text.utf8.count > 256 * 1024 { text = String(text.suffix(128 * 1024)) }
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    if lines.count > 2000 { text = lines.suffix(2000).joined(separator: "\n") }
  }
  private mutating func write(_ scalar: Unicode.Scalar, to scalars: inout String.UnicodeScalarView)
  {
    if returned {
      returned = false
      let start = scalars.lastIndex(of: "\n").map(scalars.index(after:)) ?? scalars.startIndex
      scalars.removeSubrange(start...)
    }
    scalars.append(scalar)
  }
}
