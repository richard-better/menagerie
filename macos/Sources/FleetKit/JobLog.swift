import Foundation

/// A job's output as the log shows it and the trace it gives. Text arrives in
/// chunks that may split a line anywhere; each line is timed when it ends,
/// unless the machine that wrote it said when. Nix's `internal-json` lines
/// become what Nix would have printed, and feed the trace.
public struct JobLog: Sendable {
  public private(set) var text = LogText()
  private var recorder = TraceRecorder()
  /// The line still being written, and how many of its bytes are shown. Text
  /// that cannot be Nix's is shown as it arrives; Nix's waits for its line.
  private var line = ""
  private var shown = 0
  /// The longest line kept whole. Past it a line is only shown: it is not
  /// Nix's, and it gives the trace nothing.
  static let longestLine = 64 * 1024
  /// The rest of a line too long to keep is shown as it arrives.
  private var overlong = false
  public init() {}
  public var trace: Trace { recorder.trace }

  public mutating func append(_ chunk: String, at time: Date = Date()) {
    var rest = Substring(chunk)
    while let newline = rest.firstIndex(of: "\n") {
      if overlong {
        text.append(String(rest[...newline]))
        overlong = false
      } else {
        line += rest[..<newline]
        complete(at: time)
      }
      rest = rest[rest.index(after: newline)...]
    }
    if overlong {
      text.append(String(rest))
      return
    }
    line += rest
    if line.utf8.count > Self.longestLine {
      showUnshown()
      line = ""
      shown = 0
      overlong = true
    } else if !line.isEmpty && !NixEvent.prefix.hasPrefix(line)
      && !line.hasPrefix(NixEvent.prefix)
    {
      showUnshown()
    }
  }
  /// A whole line, without its newline, written at `time` by the machine.
  public mutating func append(line written: String, at time: Date) {
    if overlong {
      text.append("\n")
      overlong = false
    }
    if !line.isEmpty {
      showUnshown()
      text.append("\n")
      recorder.line(Substring(line), at: time)
      line = ""
      shown = 0
    }
    guard written.utf8.count <= Self.longestLine else {
      text.append(written + "\n")
      return
    }
    line = written
    complete(at: time)
  }
  /// Ends the trace, and shows a last line left without a newline.
  public mutating func finish(at time: Date = Date()) {
    if !line.isEmpty {
      showUnshown()
      if !line.hasPrefix(NixEvent.prefix) { recorder.line(Substring(line), at: time) }
      line = ""
      shown = 0
    }
    recorder.finish(at: time)
  }

  /// What a log shows for one whole line, for a reader that keeps no trace:
  /// the line itself, or for one of Nix's events what Nix would have printed,
  /// which may be nothing.
  public static func shown(_ line: Substring) -> String {
    if NixEvent.isNoise(line) { return "" }
    if let event = NixEvent.parse(line) { return event.text ?? "" }
    return line + "\n"
  }
  private mutating func complete(at time: Date) {
    defer {
      line = ""
      shown = 0
    }
    let whole = Substring(line)
    if NixEvent.isNoise(whole) { return }
    if let event = NixEvent.parse(whole) {
      recorder.nix(event, at: time)
      if let said = event.text { text.append(said) }
      return
    }
    showUnshown()
    text.append("\n")
    if whole.hasPrefix(TraceRecorder.stepMarker) {
      recorder.step(String(whole.dropFirst(TraceRecorder.stepMarker.count)), at: time)
    } else {
      recorder.line(whole, at: time)
    }
  }
  private mutating func showUnshown() {
    let bytes = line.utf8
    guard shown < bytes.count else { return }
    text.append(String(decoding: bytes.dropFirst(shown), as: UTF8.self))
    shown = bytes.count
  }
}
