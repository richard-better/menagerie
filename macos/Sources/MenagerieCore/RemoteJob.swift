import Foundation
import Synchronization

/// A rebuild running on another machine in a session of its own, so it outlives
/// the connection that started it and the app. Its log and exit status are
/// files on that machine, under `$XDG_STATE_HOME/menagerie/jobs/<id>`.
public struct RemoteJob: Sendable, Equatable, Codable {
  public var id: String
  public var ssh: String
  public init(ssh: String, id: String = UUID().uuidString.lowercased()) {
    self.ssh = ssh
    self.id = id
  }
  /// The id goes into shell scripts, so it is a UUID and nothing else.
  var isValid: Bool { id.wholeMatch(of: /[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/) != nil }
}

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

  // These scripts pass through the machine's login shell, which may be fish,
  // inside single quotes: they hold no backslashes, which fish reads there.
  private static let directory = #"${XDG_STATE_HOME:-$HOME/.local/state}/menagerie/jobs"#
  /// Whether the process group `$1` still has a member, whoever owns it.
  private static let alive = #"alive() { ps -A -o pgid= | grep -qx " *$1"; }"#
  /// Saves the script on stdin and runs it in a session of its own. One
  /// rebuild runs at a time: another already running is named and left alone.
  static func startScript(_ id: String) -> String {
    #"""
    umask 077
    base=\#(directory)
    dir=$base/\#(id)
    \#(alive)
    mkdir -p "$base" || exit 1
    for other in "$base"/*; do
      [ -s "$other/pid" ] && [ ! -e "$other/status" ] || continue
      if alive "$(cat "$other/pid")"; then
        echo "menagerie-running ${other##*/}"
        exit 4
      fi
    done
    find "$base" -mindepth 1 -maxdepth 1 -type d -mtime +7 -exec rm -rf {} + 2>/dev/null
    mkdir "$dir" || exit 1
    cat >"$dir/run" || exit 1
    job='trap : TERM HUP INT; : >"$1/log"; echo $$ >"$1/pid"; env -u __ETC_PROFILE_NIX_SOURCED sh -l "$1/run" >"$1/log" 2>&1; echo $? >"$1/status.tmp"; mv "$1/status.tmp" "$1/status"'
    if command -v setsid >/dev/null 2>&1; then
      setsid sh -c "$job" menagerie "$dir" </dev/null >/dev/null 2>&1 &
    elif command -v perl >/dev/null 2>&1; then
      perl -MPOSIX -e 'setsid(); exec @ARGV' sh -c "$job" menagerie "$dir" </dev/null >/dev/null 2>&1 &
    else
      echo 'This machine has neither setsid nor perl to run the rebuild on its own.'
      exit 1
    fi
    n=0
    while [ ! -s "$dir/pid" ] && [ "$n" -lt 50 ]; do
      sleep 0.1
      n=$((n + 1))
    done
    [ -s "$dir/pid" ] || { echo 'The rebuild did not start.'; exit 1; }
    """#
  }
  /// Prints the log from byte `offset` as it grows, then one line saying how
  /// the job ended: its exit status, `lost` if it died without one, or `gone`
  /// if the machine no longer knows it.
  static func followScript(_ id: String, offset: Int) -> String {
    #"""
    dir=\#(directory)/\#(id)
    \#(alive)
    [ -e "$dir/log" ] || { echo 'menagerie-job \#(id) gone'; exit 0; }
    off=\#(offset)
    drain() {
      size=$(($(wc -c <"$dir/log")))
      if [ "$size" -gt "$off" ]; then
        tail -c "+$((off + 1))" "$dir/log" | head -c "$((size - off))"
        off=$size
      fi
    }
    while :; do
      if [ -e "$dir/status" ]; then
        drain
        echo "menagerie-job \#(id) exit $(cat "$dir/status")"
        exit 0
      fi
      if ! alive "$(cat "$dir/pid" 2>/dev/null)"; then
        sleep 1
        [ -e "$dir/status" ] && continue
        drain
        echo 'menagerie-job \#(id) lost'
        exit 0
      fi
      drain
      sleep 1
    done
    """#
  }
  /// Ends the job's whole process group, as the user and then through sudo for
  /// what runs as root. Exits 3 if something in it is beyond both.
  static func cancelScript(_ id: String) -> String {
    #"""
    dir=\#(directory)/\#(id)
    \#(alive)
    pid=$(cat "$dir/pid" 2>/dev/null)
    [ -n "$pid" ] || exit 0
    stop() {
      kill -s "$1" -- "-$pid" 2>/dev/null
      sudo -n kill -s "$1" -- "-$pid" 2>/dev/null
    }
    gone() {
      n=0
      while alive "$pid"; do
        [ "$n" -lt "$1" ] || return 1
        sleep 0.2
        n=$((n + 1))
      done
    }
    stop TERM
    gone 25 && exit 0
    stop KILL
    gone 10 && exit 0
    exit 3
    """#
  }

  /// Starts `script` on the machine as `job` and follows it to its end.
  public static func run(
    script: String, job: RemoteJob, shell: @escaping Shell, timeout: TimeInterval,
    cancel: Cancellation, observer: Observer = Observer(),
    signIn: @escaping @Sendable (URL?) -> Void = { _ in },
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
      if cancel.isCancelled { _ = try? Runner.run(shell(cancelScript(job.id), Data(), 30)) }
      observer.ended(job)
      throw error
    }
    if result.status == 4,
      let running = result.output.firstMatch(of: /(?m)^menagerie-running (\S+)$/)
    {
      observer.ended(job)
      job.id = String(running.1)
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
      output: output)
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
        shell(startScript(job.id), Data(script.utf8), .infinity),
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
  /// the following.
  public static func follow(
    _ job: RemoteJob, shell: @escaping Shell, timeout: TimeInterval, cancel: Cancellation,
    observer: Observer = Observer(), signIn: @escaping @Sendable (URL?) -> Void = { _ in },
    output: @escaping @Sendable (String) -> Void
  ) throws {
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
            let result = try? Runner.run(shell(cancelScript(job.id), Data(), 30))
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
      let reader = Mutex((stream: JobStream(id: job.id), text: UTF8Chunks()))
      var failures = 0
      while !cancel.isLeaving {
        let connection = Cancellation()
        state.withLock { $0.connection = connection }
        let before = reader.withLock { $0.stream.offset }
        // Each connection may be held for a sign-in of its own.
        let watch = SignInWatch(report: signIn)
        _ = try? Runner.run(
          shell(followScript(job.id, offset: before), Data(), .infinity),
          standardOutput: { data in
            watch.standardOutput(data)
            let shown = reader.withLock { $0.text.decode($0.stream.feed(data)) }
            if !shown.isEmpty { output(shown) }
          }, standardError: watch.standardError, cancel: connection
        )
        watch.finish()
        let stream = reader.withLock { $0.stream }
        if let ending = stream.ending { return ending }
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

/// Splits what a follower prints into the log's bytes and the line that ends it.
struct JobStream {
  enum Ending: Equatable {
    case exit(Int32)
    case lost, gone
  }
  private let marker: [UInt8]
  private var held: [UInt8] = []
  private(set) var ending: Ending?
  /// How many bytes of the log have been passed on, to resume from.
  private(set) var offset = 0
  init(id: String) { marker = Array("menagerie-job \(id) ".utf8) }
  /// Returns the log bytes in `data`, holding back what may be the last line.
  mutating func feed(_ data: Data) -> Data {
    guard ending == nil else { return Data() }
    held.append(contentsOf: data)
    var keep = held.count
    if let start = held.firstRange(of: marker)?.lowerBound {
      keep = start
      let rest = held[(start + marker.count)...]
      if let end = rest.firstIndex(of: 10) {
        let word = String(decoding: rest[..<end], as: UTF8.self)
        if word.hasPrefix("exit "), let status = Int32(word.dropFirst(5)) {
          ending = .exit(status)
        } else {
          ending = word == "gone" ? .gone : .lost
        }
      }
    } else {
      // The marker may have begun at the end of this chunk.
      for length in stride(from: min(marker.count - 1, held.count), to: 0, by: -1)
      where held.suffix(length).elementsEqual(marker.prefix(length)) {
        keep = held.count - length
        break
      }
    }
    let log = Data(held[..<keep])
    held.removeFirst(keep)
    if ending != nil { held = [] }
    offset += log.count
    return log
  }
}

/// Decodes UTF-8 that arrives in chunks, keeping a character split across two
/// whole.
struct UTF8Chunks {
  private var tail = Data()
  mutating func decode(_ data: Data) -> String {
    var bytes = tail + data
    tail = Data()
    // An unfinished character is at most three bytes: a lead with too few
    // continuation bytes after it.
    for back in 1...3 where back <= bytes.count {
      let byte = bytes[bytes.count - back]
      if byte & 0xc0 == 0x80 { continue }
      let length = byte >= 0xf0 ? 4 : byte >= 0xe0 ? 3 : byte >= 0xc0 ? 2 : 1
      if length > back {
        tail = bytes.suffix(back)
        bytes.removeLast(back)
      }
      break
    }
    return String(decoding: bytes, as: UTF8.self)
  }
}
