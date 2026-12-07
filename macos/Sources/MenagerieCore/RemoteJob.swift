import Foundation
import Synchronization

public enum Remote {
  /// Runs a script on the machine: over SSH, or in tests in a local shell.
  public typealias Shell =
    @Sendable (_ script: String, _ input: Data, _ timeout: TimeInterval) -> Command
  /// No terminal is asked for: nothing on the machine hangs on this connection.
  public static func ssh(_ destination: String) -> Shell {
    { script, input, timeout in
      Command(
        "/usr/bin/ssh",
        [
          "-o", "BatchMode=yes", "-o", "ConnectTimeout=10", "-o", "ServerAliveInterval=15",
          "-o", "ServerAliveCountMax=3", "--", destination, "sh -c " + shellQuote(script),
        ], input: input, timeout: timeout)
    }
  }
  /// Told as a job starts and once it is known to have ended, to keep a record
  /// that survives the app. A job the app leaves or loses sight of has not ended.
  public struct Observer: Sendable {
    public var began: @Sendable (RemoteJob) -> Void
    public var ended: @Sendable (RemoteJob) -> Void
    public init(
      began: @escaping @Sendable (RemoteJob) -> Void = { _ in },
      ended: @escaping @Sendable (RemoteJob) -> Void = { _ in }
    ) {
      self.began = began
      self.ended = ended
    }
  }

  /// Starts `script` on the machine as `job` and follows it to its end.
  public static func run(
    script: String, job: RemoteJob, shell: @escaping Shell, timeout: TimeInterval,
    cancel: Cancellation, observer: Observer = Observer(),
    signIn: @escaping @Sendable (URL?) -> Void = { _ in },
    stamped: (@Sendable (String, Date) -> Void)? = nil,
    output: @escaping @Sendable (String) -> Void
  ) throws {
    guard job.isValid else { throw FleetError("Invalid job id") }
    var job = job
    observer.began(job)
    let result: CommandResult
    do {
      result = try start(job, script: script, shell: shell, cancel: cancel, signIn: signIn)
    } catch {
      // Leaving mid-start, the job may or may not be running: its record
      // stays, and the next launch finds out.
      if cancel.isLeaving { throw error }
      // A start the user cancelled may still have gone through.
      if cancel.isCancelled { _ = try? Runner.run(shell(RemoteScripts.cancel(job.id), Data(), 30)) }
      observer.ended(job)
      throw error
    }
    if result.status == 4, let running = RemoteScripts.running(in: result.output) {
      observer.ended(job)
      job.id = running
      guard job.isValid else { throw FleetError("Another rebuild is running on this machine") }
      observer.began(job)
      output("A rebuild is already running on this machine. Following it.\n")
    } else if result.status != 0 {
      observer.ended(job)
      let said = (result.output + result.errorOutput).trimmingCharacters(
        in: .whitespacesAndNewlines)
      throw FleetError(said.isEmpty ? "Could not start the rebuild (\(result.status))" : said)
    }
    try follow(
      job, shell: shell, timeout: timeout, cancel: cancel, observer: observer, signIn: signIn,
      stamped: stamped, output: output)
  }

  /// Runs the start script. It has a minute, and a connection Tailscale holds
  /// for a sign-in has as long as Tailscale holds it, 30 minutes, on top.
  private static func start(
    _ job: RemoteJob, script: String, shell: Shell, cancel: Cancellation,
    signIn: @escaping @Sendable (URL?) -> Void
  ) throws -> CommandResult {
    let deadline = Mutex(awakeSeconds() + 60)
    let watch = SignInWatch { url in
      if url != nil { deadline.withLock { $0 = awakeSeconds() + 60 + 1800 } }
      signIn(url)
    }
    let starting = Cancellation(parent: cancel)
    let timedOut = Atomic(false)
    let done = Atomic(false)
    let watcherDone = DispatchSemaphore(value: 0)
    // Cancellation is a flag to poll, and the connection below blocks.
    Thread.detachNewThread {
      defer { watcherDone.signal() }
      while !done.load(ordering: .acquiring) {
        if awakeSeconds() > deadline.withLock({ $0 }) {
          timedOut.store(true, ordering: .releasing)
          starting.cancel()
          return
        }
        usleep(100_000)
      }
    }
    defer {
      watch.finish()
      done.store(true, ordering: .releasing)
      watcherDone.wait()
    }
    do {
      return try Runner.run(
        shell(RemoteScripts.start(job.id), Data(script.utf8), .infinity),
        standardOutput: watch.standardOutput, standardError: watch.standardError,
        cancel: starting)
    } catch  where timedOut.load(ordering: .acquiring) && !cancel.isCancelled {
      throw FleetError("Starting the rebuild timed out")
    }
  }

  private struct Following {
    var connection: Cancellation?
    var finished = false
    /// Why the job was told to stop: "Cancelled", or that it ran out of time.
    var stopped: String?
  }
  /// Follows a job already running on the machine to its end, reconnecting if
  /// the connection drops. Cancelling ends the job there; leaving ends only
  /// the following. Lines of its log go to `stamped` with the time the machine
  /// wrote them, or without it to `output`, with the job's own notes.
  public static func follow(
    _ job: RemoteJob, shell: @escaping Shell, timeout: TimeInterval, cancel: Cancellation,
    observer: Observer = Observer(), signIn: @escaping @Sendable (URL?) -> Void = { _ in },
    stamped: (@Sendable (String, Date) -> Void)? = nil,
    output: @escaping @Sendable (String) -> Void
  ) throws {
    let pass: @Sendable ([StampedLines.Piece]) -> Void = { pieces in
      for piece in pieces {
        switch piece {
        case .text(let text): output(text)
        case .line(let line, let time):
          if let stamped { stamped(line, time) } else { output(line + "\n") }
        }
      }
    }
    guard job.isValid else { throw FleetError("Invalid job id") }
    let state = Mutex(Following())
    let watcherDone = DispatchSemaphore(value: 0)
    let ending: JobStream.Ending? = {
      // Cancellation is a flag to poll, and the connection below blocks: this
      // thread acts on the flag meanwhile.
      Thread.detachNewThread {
        defer { watcherDone.signal() }
        let began = awakeSeconds()
        var retry = 0.0
        while !state.withLock({ $0.finished }) {
          if cancel.isLeaving {
            state.withLock { $0.connection }?.cancel()
            return
          }
          let late = awakeSeconds() - began > timeout
          if (cancel.isCancelled || late) && awakeSeconds() >= retry {
            state.withLock { $0.stopped = $0.stopped ?? (late ? "Timed out" : "Cancelled") }
            let result = try? Runner.run(shell(RemoteScripts.cancel(job.id), Data(), 30))
            switch result?.status {
            case 0: retry = .infinity
            case 3:
              retry = .infinity
              output(
                "\nThis rebuild runs as root and cannot be stopped from here. Waiting for it…\n")
            default:
              retry = awakeSeconds() + 10
              output("\nCould not reach the machine to stop the rebuild. Trying again…\n")
            }
          }
          usleep(100_000)
        }
      }
      defer {
        state.withLock { $0.finished = true }
        watcherDone.wait()
      }
      let reader = Mutex(
        (stream: JobStream(id: job.id), text: UTF8Chunks(), lines: StampedLines()))
      var failures = 0
      while !cancel.isLeaving {
        let connection = Cancellation()
        state.withLock { $0.connection = connection }
        let before = reader.withLock { $0.stream.offset }
        // Each connection may be held for a sign-in of its own.
        let watch = SignInWatch(report: signIn)
        _ = try? Runner.run(
          shell(RemoteScripts.follow(job.id, offset: before), Data(), .infinity),
          standardOutput: { data in
            watch.standardOutput(data)
            pass(reader.withLock { $0.lines.feed($0.text.decode($0.stream.feed(data))) })
          }, standardError: watch.standardError, cancel: connection
        )
        watch.finish()
        let stream = reader.withLock { $0.stream }
        if let ending = stream.ending {
          pass(reader.withLock { $0.lines.finish() })
          return ending
        }
        if cancel.isLeaving { return nil }
        // The connection ended first; the job carries on without it.
        failures = stream.offset > before ? 1 : failures + 1
        if failures > 60 { return nil }
        if failures == 1 { output("\nConnection lost. The rebuild carries on; reconnecting…\n") }
        for _ in 0..<50 where !cancel.isLeaving { usleep(100_000) }
      }
      return nil
    }()
    let stopped = state.withLock { $0.stopped }
    guard let ending else {
      throw FleetError(
        cancel.isLeaving
          ? "Left running on the machine"
          : "Lost the connection. The rebuild carries on there; sync again to follow it.")
    }
    observer.ended(job)
    switch ending {
    case .exit(0): return
    case .exit(let status): throw FleetError(stopped ?? "Failed with exit status \(status)")
    case .lost: throw FleetError(stopped ?? "The rebuild ended without saying how it went")
    case .gone: throw FleetError("That rebuild is no longer on the machine")
    }
  }
}
