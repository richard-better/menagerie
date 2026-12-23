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
    /// What the rebuild printed, with the times its machine gave the lines.
    var output: @Sendable ([StampedLines.Piece]) -> Void = { _ in }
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
    let append: @Sendable (Data) -> Void = { data in output.withLock { $0.append(data) } }
    let status = try await run(
      shell(RemoteScripts.start(job.id)), input: Data(script.utf8), on: destination,
      within: .seconds(60), late: "Starting the rebuild timed out", signIn: events.signIn,
      output: append, errorOutput: append)
    let said = String(decoding: output.withLock { $0 }, as: UTF8.self)
    if status == 4, let running = RemoteScripts.running(in: said) {
      let other = RemoteJob(ssh: job.ssh, id: running)
      guard other.isValid else { throw FleetError("Another rebuild is running on the machine") }
      events.output([.text("A rebuild is already running on this machine. Following it.\n")])
      return other
    }
    guard status == 0 else {
      let trimmed = said.trimmingCharacters(in: .whitespacesAndNewlines)
      throw FleetError(trimmed.isEmpty ? "Could not start the rebuild (\(status))" : trimmed)
    }
    return job
  }

  /// Runs `command` to its end and gives what it printed.
  static func output(
    of command: String, input: String, on destination: SSHDestination, within limit: Duration,
    signIn: @escaping @Sendable (URL?) -> Void
  ) async throws -> CommandResult {
    let output = OutputBuffer()
    let status = try await run(
      command, input: Data(input.utf8), on: destination, within: limit,
      late: "\(destination.host) took too long to answer", signIn: signIn, output: output.append,
      errorOutput: output.appendError)
    return CommandResult(status: status, output: output.text, errorOutput: output.error)
  }

  /// Runs `command` within `limit`, and on top of that for as long as Tailscale
  /// holds a connection for a sign-in, 30 minutes.
  private static func run(
    _ command: String, input: Data, on destination: SSHDestination, within limit: Duration,
    late: String, signIn: @escaping @Sendable (URL?) -> Void,
    output: @escaping @Sendable (Data) -> Void, errorOutput: @escaping @Sendable (Data) -> Void
  ) async throws -> Int32 {
    let deadline = Mutex(ContinuousClock.now + limit)
    let watch = SignInBanner(report: { url in
      if url != nil { deadline.withLock { $0 = ContinuousClock.now + limit + .seconds(1800) } }
      signIn(url)
    })
    defer { watch.finish() }
    return try await withThrowingTaskGroup(of: Int32?.self) { group in
      group.addTask {
        try await SSHClient.run(
          command, on: destination, input: input,
          streams: .init(
            banner: watch.banner, authenticated: watch.connected, output: output,
            errorOutput: errorOutput))
      }
      group.addTask {
        while ContinuousClock.now < deadline.withLock({ $0 }) {
          try await Task.sleep(for: .seconds(1))
        }
        return nil
      }
      defer { group.cancelAll() }
      guard let first = try await group.next(), let status = first else { throw FleetError(late) }
      return status
    }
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
    let show: @Sendable ([StampedLines.Piece]) -> Void = { pieces in
      if !pieces.isEmpty { events.output(pieces) }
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
        events.output([.text("\nConnection lost. The rebuild carries on; reconnecting…\n")])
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
