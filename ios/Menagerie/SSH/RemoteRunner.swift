import FleetKit
import Foundation
import Synchronization

/// Starts, follows and cancels a rebuild on another machine with the Mac's own
/// scripts (`RemoteScripts`): the rebuild runs there in a session of its own,
/// with its log and exit status in files, so a connection that drops, or an
/// app that is suspended or quits, leaves it running, and following picks the
/// log up where it left off.
enum RemoteRunner {
  /// What a run tells the app as it goes.
  struct Events: Sendable {
    /// Tailscale's sign-in link while it holds a connection, then nil.
    var signIn: @Sendable (URL?) -> Void = { _ in }
    var output: @Sendable (String) -> Void = { _ in }
    /// The job that is running, once known: this one, or one already running.
    var began: @Sendable (RemoteJob) -> Void = { _ in }
  }

  /// Starts `script` as `job` and returns the job that runs: `job`, or one
  /// that was already running on the machine, which the caller follows instead.
  static func start(
    _ script: String, job: RemoteJob, on destination: SSHDestination, events: Events
  ) async throws -> RemoteJob {
    guard job.isValid else { throw FleetError("Invalid job id") }
    let output = Mutex(Data())
    // A minute to start, and as long as Tailscale holds a connection for a
    // sign-in, 30 minutes, on top.
    let deadline = Mutex(ContinuousClock.now + .seconds(60))
    let watch = SignInBanner(report: { url in
      if url != nil { deadline.withLock { $0 = ContinuousClock.now + .seconds(60 + 1800) } }
      events.signIn(url)
    })
    defer { watch.finish() }
    let status = try await withThrowingTaskGroup(of: Int32?.self) { group in
      group.addTask {
        try await SSHClient.run(
          shell(RemoteScripts.start(job.id)), on: destination, input: Data(script.utf8),
          streams: .init(
            banner: watch.banner, authenticated: watch.connected,
            output: { data in output.withLock { $0.append(data) } },
            errorOutput: { data in output.withLock { $0.append(data) } }))
      }
      group.addTask {
        while ContinuousClock.now < deadline.withLock({ $0 }) {
          try await Task.sleep(for: .seconds(1))
        }
        return nil
      }
      defer { group.cancelAll() }
      guard let first = try await group.next(), let status = first else {
        throw FleetError("Starting the rebuild timed out")
      }
      return status
    }
    let said = String(decoding: output.withLock { $0 }, as: UTF8.self)
    if status == 4, let running = RemoteScripts.running(in: said) {
      let other = RemoteJob(ssh: job.ssh, id: running)
      guard other.isValid else { throw FleetError("Another rebuild is running on the machine") }
      events.output("A rebuild is already running on this machine. Following it.\n")
      return other
    }
    guard status == 0 else {
      let trimmed = said.trimmingCharacters(in: .whitespacesAndNewlines)
      throw FleetError(trimmed.isEmpty ? "Could not start the rebuild (\(status))" : trimmed)
    }
    return job
  }

  /// How a followed job ended.
  enum Ending: Equatable {
    case exit(Int32)
    case lost, gone
  }
  /// Follows a running job's log to its end, reconnecting while the machine
  /// cannot be reached. Cancelling the task stops following, not the job.
  static func follow(_ job: RemoteJob, on destination: SSHDestination, events: Events)
    async throws -> Ending
  {
    guard job.isValid else { throw FleetError("Invalid job id") }
    let reader = Mutex(
      (stream: JobStream(id: job.id), text: UTF8Chunks(), lines: StampedLines()))
    // The machine stamps each line with its time; the log shows the lines, and
    // Nix's events as Nix would have printed them.
    let show: @Sendable ([StampedLines.Piece]) -> Void = { pieces in
      let shown = pieces.map { piece in
        switch piece {
        case .text(let text): text
        case .line(let line, _): JobLog.shown(Substring(line))
        }
      }.joined()
      if !shown.isEmpty { events.output(shown) }
    }
    var failures = 0
    while true {
      try Task.checkCancellation()
      let before = reader.withLock { $0.stream.offset }
      // Each connection may be held for a sign-in of its own.
      let watch = SignInBanner(report: events.signIn)
      _ = try? await SSHClient.run(
        shell(RemoteScripts.follow(job.id, offset: before)), on: destination,
        streams: .init(
          banner: watch.banner, authenticated: watch.connected,
          output: { data in
            show(reader.withLock { $0.lines.feed($0.text.decode($0.stream.feed(data))) })
          }))
      watch.finish()
      try Task.checkCancellation()
      let stream = reader.withLock { $0.stream }
      if stream.ending != nil { show(reader.withLock { $0.lines.finish() }) }
      switch stream.ending {
      case .exit(let status): return .exit(status)
      case .lost: return .lost
      case .gone: return .gone
      case nil: break
      }
      // The connection ended first; the job carries on without it.
      failures = stream.offset > before ? 1 : failures + 1
      if failures > 60 {
        throw FleetError("Lost the connection. The rebuild carries on there.")
      }
      if failures == 1 {
        events.output("\nConnection lost. The rebuild carries on; reconnecting…\n")
      }
      try await Task.sleep(for: .seconds(5))
    }
  }

  /// Ends the job's process group on the machine. Returns false if part of it
  /// runs as root beyond `sudo -n`, and keeps running.
  static func cancel(_ job: RemoteJob, on destination: SSHDestination) async throws -> Bool {
    guard job.isValid else { throw FleetError("Invalid job id") }
    let status = try await SSHClient.run(shell(RemoteScripts.cancel(job.id)), on: destination)
    switch status {
    case 0: return true
    case 3: return false
    default: throw FleetError("Could not stop the rebuild (\(status))")
    }
  }

  /// The command line for a script: the machine's login shell may be fish, so
  /// the script runs under `sh`, as the Mac runs it.
  static func shell(_ script: String) -> String { "sh -c " + shellQuote(script) }
}

/// Watches one connection for Tailscale's sign-in banner. Only a banner can
/// carry the link, and banners come before the connection is let in, which
/// ends the watch.
final class SignInBanner: Sendable {
  private let state = Mutex((url: URL?.none, connected: false))
  private let report: @Sendable (URL?) -> Void
  init(report: @escaping @Sendable (URL?) -> Void) { self.report = report }
  var banner: @Sendable (String) -> Void {
    { [self] text in
      guard let url = TailscaleSignIn.link(in: text.hasSuffix("\n") ? text : text + "\n") else {
        return
      }
      let new = state.withLock { state in
        guard !state.connected else { return false }
        state.url = url
        return true
      }
      if new { report(url) }
    }
  }
  /// The machine let the connection in.
  func connected() {
    let cleared = state.withLock { state in
      defer { state = (nil, true) }
      return state.url != nil
    }
    if cleared { report(nil) }
  }
  /// The connection ended: whatever it waited for, it waits no more.
  func finish() {
    let cleared = state.withLock { state in
      defer { state.url = nil }
      return state.url != nil
    }
    if cleared { report(nil) }
  }
}
