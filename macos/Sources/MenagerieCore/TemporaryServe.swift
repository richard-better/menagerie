import FleetKit
import Foundation
import Synchronization

/// Publishes a loopback port on the tailnet for as long as this lives, and no
/// longer than the app does. Tailscale names each caller in a PROXY line ahead
/// of what the caller sends, and takes the connection itself, so macOS has no
/// incoming connection to ask about.
public final class TemporaryServe: Sendable {
  private let process: Process
  private let hold = Pipe()
  /// `ended` hears what Tailscale said if it stops before `stop()`.
  public init(port: UInt16, ended: @escaping @Sendable (String) -> Void) throws {
    guard let executable = Tailnet.executable else {
      throw FleetError("Install Tailscale on this Mac.")
    }
    let process = Process()
    self.process = process
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.environment = Tailnet.environment
    // Tailscale serves until it is stopped, and would outlive an app that
    // crashed. The shell stops it once the app's end of the pipe closes, and
    // what it started with it: the client may be a wrapper script.
    process.arguments = [
      "-c",
      """
      exec 3<&0
      "$@" 3<&- </dev/null & pid=$!
      (cat <&3; pkill -P "$pid"; kill "$pid") >/dev/null 2>&1 &
      wait "$pid"
      """, "sh", executable, "serve", "--tcp", String(port), "--proxy-protocol", "1",
      "tcp://127.0.0.1:\(port)",
    ]
    let output = Pipe()
    let said = Mutex("")
    process.standardInput = hold
    process.standardOutput = output
    process.standardError = output
    output.fileHandleForReading.readabilityHandler = { handle in
      let data = handle.availableData
      guard !data.isEmpty else {
        handle.readabilityHandler = nil
        return
      }
      said.withLock { $0 = String(($0 + String(decoding: data, as: UTF8.self)).suffix(4096)) }
    }
    process.terminationHandler = { _ in
      ended(Self.reason(said.withLock { $0 }))
    }
    try process.run()
  }
  /// A client too old for the PROXY line answers with all of its usage.
  static func reason(_ said: String) -> String {
    said.contains("flag provided but not defined")
      ? "Update Tailscale on this Mac to pair an iPhone. It takes version 1.92 or newer."
      : said.trimmingCharacters(in: .whitespacesAndNewlines)
  }
  public func stop() {
    process.terminationHandler = nil
    try? hold.fileHandleForWriting.close()
  }
  deinit { stop() }
}
