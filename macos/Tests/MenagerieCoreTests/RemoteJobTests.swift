import Foundation
import Synchronization
import Testing

@testable import MenagerieCore

/// Waits for `buffer` to hold `text`, failing rather than hanging if it never does.
private func wait(for text: String, in buffer: OutputBuffer) async throws {
  let deadline = ContinuousClock.now + .seconds(30)
  while !buffer.text.contains(text) {
    guard ContinuousClock.now < deadline else {
      throw FleetError("Waited for \"\(text)\" and saw \"\(buffer.text)\"")
    }
    try await Task.sleep(for: .milliseconds(20))
  }
}
/// A machine that is this one: the scripts run in a local shell, with a state
/// directory of their own, as they would at the far end of SSH.
private final class Machine: Sendable {
  let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let shell: String
  let log = OutputBuffer()
  let began = Mutex<[RemoteJob]>([])
  let ended = Mutex<[RemoteJob]>([])
  /// Ends the first connection that follows after this long, as a network would.
  let drop = Mutex<TimeInterval?>(nil)
  init(shell: String) throws {
    self.shell = shell
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
  }
  deinit { try? FileManager.default.removeItem(at: home) }
  var run: Remote.Shell {
    { [self] script, input, timeout in
      var timeout = timeout
      if script.contains("drain()"), let cut = drop.withLock({ $0 }) {
        drop.withLock { $0 = nil }
        timeout = cut
      }
      var command = Command(shell, ["-c", script], input: input, timeout: timeout)
      command.environment = [
        "HOME": home.path, "XDG_STATE_HOME": home.path,
        "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
      ]
      return command
    }
  }
  var observer: Remote.Observer {
    Remote.Observer(
      began: { [self] job in began.withLock { $0.append(job) } },
      ended: { [self] job in ended.withLock { $0.append(job) } })
  }
  func start(_ script: String, cancel: Cancellation = Cancellation()) -> Task<Void, any Error> {
    blocking { [self] in
      try Remote.run(
        script: script, job: RemoteJob(ssh: "test"), shell: run, timeout: 60, cancel: cancel,
        observer: observer
      ) { [log] in log.append($0) }
    }
  }
  func said(_ text: String) async throws { try await wait(for: text, in: log) }
  /// A script line that waits here until `release()`.
  let gate = "while [ ! -e \"$HOME/go\" ]; do sleep 0.1; done"
  func release() { FileManager.default.createFile(atPath: home.path + "/go", contents: nil) }
  func status(_ job: RemoteJob) -> String? {
    try? String(
      contentsOf: home.appendingPathComponent("menagerie/jobs/\(job.id)/status"), encoding: .utf8
    ).trimmingCharacters(in: .whitespacesAndNewlines)
  }
}
private let shells = ["/bin/sh", "/bin/dash"]

@Test(arguments: shells) func aRemoteJobRunsToItsEndAndReportsItsStatus(shell: String) async throws
{
  let machine = try Machine(shell: shell)
  try await machine.start("echo one; printf 'caf\\303\\251 '; echo two").value
  #expect(machine.log.text == "one\ncafé two\n")
  let job = try #require(machine.began.withLock { $0 }.first)
  #expect(machine.ended.withLock { $0 } == [job] && machine.status(job) == "0")
  let failing = try Machine(shell: shell)
  await #expect {
    try await failing.start("echo broke >&2; exit 7").value
  } throws: {
    String(describing: $0) == "Failed with exit status 7"
  }
  #expect(failing.log.text == "broke\n" && failing.ended.withLock { $0.count } == 1)
}

@Test(arguments: shells) func theMachineTimesEachLineAndDropsNixProgress(shell: String)
  async throws
{
  let machine = try Machine(shell: shell)
  let lines = Mutex<[(String, Date)]>([])
  let before = Date().addingTimeInterval(-1)
  let script = """
    echo one
    echo '@nix {"action":"result","fields":[1,2,0,0],"id":7,"type":105}'
    echo '@nix {"action":"result","fields":["buildPhase"],"id":7,"type":104}'
    printf 'last'
    """
  try await blocking { [machine] in
    try Remote.run(
      script: script, job: RemoteJob(ssh: "test"), shell: machine.run, timeout: 60,
      cancel: Cancellation(), stamped: { line, time in lines.withLock { $0.append((line, time)) } }
    ) { machine.log.append($0) }
  }.value
  let seen = lines.withLock { $0 }
  #expect(
    seen.map(\.0) == [
      "one", #"@nix {"action":"result","fields":["buildPhase"],"id":7,"type":104}"#, "last",
    ])
  #expect(seen.allSatisfy { $0.1 >= before && $0.1 <= Date().addingTimeInterval(1) })
  #expect(machine.log.text.isEmpty)
}

@Test(arguments: shells) func leavingKeepsTheJobRunningToBeFollowedAgain(shell: String) async throws
{
  let machine = try Machine(shell: shell)
  let cancel = Cancellation()
  let first = machine.start("echo started; \(machine.gate); echo finished", cancel: cancel)
  try await machine.said("started")
  cancel.leave()
  await #expect {
    try await first.value
  } throws: {
    String(describing: $0) == "Left running on the machine"
  }
  let job = try #require(machine.began.withLock { $0 }.first)
  #expect(machine.ended.withLock { $0 }.isEmpty && machine.status(job) == nil)
  // As the app does on its next launch, from the start of the log.
  let again = OutputBuffer()
  let following = blocking {
    try Remote.follow(
      job, shell: machine.run, timeout: 60, cancel: Cancellation(), observer: machine.observer
    ) { again.append($0) }
  }
  try await wait(for: "started", in: again)
  machine.release()
  try await following.value
  #expect(again.text == "started\nfinished\n")
  #expect(machine.ended.withLock { $0 } == [job] && machine.status(job) == "0")
}

@Test(arguments: shells) func cancellingEndsTheJobOnTheMachine(shell: String) async throws {
  let machine = try Machine(shell: shell)
  let cancel = Cancellation()
  // The child outlasts any test run, so only the cancel can end it.
  let task = machine.start("echo started; sleep 3600 & echo child:$!; wait", cancel: cancel)
  try await machine.said("child:")
  let child = try #require(
    machine.log.text.firstMatch(of: /child:(\d+)/).flatMap { Int32($0.1) })
  cancel.cancel()
  await #expect {
    try await task.value
  } throws: {
    String(describing: $0) == "Cancelled"
  }
  #expect(kill(child, 0) == -1 && errno == ESRCH)
  #expect(machine.ended.withLock { $0.count } == 1)
}

@Test(arguments: shells) func aSecondRebuildFollowsTheOneAlreadyRunning(shell: String) async throws
{
  let machine = try Machine(shell: shell)
  let first = machine.start("echo first started; \(machine.gate); echo first finished")
  try await machine.said("first started")
  let running = try #require(machine.began.withLock { $0 }.first)
  let second = OutputBuffer()
  let adopted = Mutex<[RemoteJob]>([])
  let follower = blocking {
    try Remote.run(
      script: "echo must not run", job: RemoteJob(ssh: "test"), shell: machine.run, timeout: 60,
      cancel: Cancellation(),
      observer: Remote.Observer(began: { job in adopted.withLock { $0.append(job) } })
    ) { second.append($0) }
  }
  try await wait(for: "first started", in: second)
  machine.release()
  try await follower.value
  try await first.value
  #expect(adopted.withLock { $0 }.last == running)
  #expect(second.text.contains("already running") && second.text.contains("first finished"))
  #expect(!second.text.contains("must not run"))
}

@Test func aDroppedConnectionResumesWhereTheLogLeftOff() async throws {
  let machine = try Machine(shell: "/bin/sh")
  machine.drop.withLock { $0 = 2.5 }
  try await machine.start("for i in 1 2 3 4 5 6 7 8; do echo line $i; sleep 1; done").value
  let lines = machine.log.text.split(separator: "\n").filter { $0.hasPrefix("line") }
  #expect(lines == (1...8).map { "line \($0)" })
  #expect(machine.log.text.contains("Connection lost"))
}

@Test func theEndingLineIsFoundAcrossChunksAndOnlyForItsOwnJob() {
  let id = "01234567-89ab-cdef-0123-456789abcdef"
  var stream = JobStream(id: id)
  var log = Data()
  let other = "menagerie-job ffffffff-89ab-cdef-0123-456789abcdef exit 0\n"
  for chunk in ["build output\n" + other + "menager", "ie-job \(id) ex", "it 143\nnever shown"] {
    log += stream.feed(Data(chunk.utf8))
  }
  #expect(String(decoding: log, as: UTF8.self) == "build output\n" + other)
  #expect(stream.ending == .exit(143) && stream.offset == log.count)
  var text = UTF8Chunks()
  let bytes = Array("é€😀".utf8)
  #expect(bytes.map { text.decode(Data([$0])) }.joined() == "é€😀")
  #expect(!RemoteJob(ssh: "x", id: "$(reboot)").isValid && RemoteJob(ssh: "x").isValid)
}

/// Opt-in, as it needs a machine: `MENAGERIE_TEST_SSH=me@server swift test
/// --filter overRealSSH`. It runs harmless commands there, through whatever
/// login shell and `sh` the machine has.
@Test(.enabled(if: ProcessInfo.processInfo.environment["MENAGERIE_TEST_SSH"] != nil))
func overRealSSHAJobOutlivesItsConnectionAndCancels() async throws {
  let destination = ProcessInfo.processInfo.environment["MENAGERIE_TEST_SSH"]!
  let shell = Remote.ssh(destination)
  let log = OutputBuffer()
  let jobs = Mutex<[RemoteJob]>([])
  let observer = Remote.Observer(began: { job in jobs.withLock { $0.append(job) } })
  let leaving = Cancellation()
  let first = blocking {
    try Remote.run(
      script: "echo \"quote 'and' $HOME\"; sleep 6; echo finished",
      job: RemoteJob(ssh: destination),
      shell: shell, timeout: 120, cancel: leaving, observer: observer
    ) { log.append($0) }
  }
  try await wait(for: "quote 'and' /", in: log)
  leaving.leave()
  await #expect(throws: (any Error).self) { try await first.value }
  let job = try #require(jobs.withLock { $0 }.first)
  let again = OutputBuffer()
  let times = Mutex<[Date]>([])
  try await blocking {
    try Remote.follow(
      job, shell: shell, timeout: 120, cancel: Cancellation(),
      stamped: { line, time in
        times.withLock { $0.append(time) }
        again.append(line + "\n")
      }
    ) { again.append($0) }
  }.value
  #expect(again.text.hasPrefix("quote 'and' /") && again.text.hasSuffix("finished\n"))
  // Whatever awk the machine has, each line carries a time near now.
  #expect(times.withLock { $0.count } == 2)
  #expect(times.withLock { $0 }.allSatisfy { abs($0.timeIntervalSinceNow) < 60 })

  let cancel = Cancellation()
  let stopped = OutputBuffer()
  let second = blocking {
    try Remote.run(
      script: "echo started; sleep 300", job: RemoteJob(ssh: destination), shell: shell,
      timeout: 120, cancel: cancel
    ) { stopped.append($0) }
  }
  try await wait(for: "started", in: stopped)
  cancel.cancel()
  await #expect {
    try await second.value
  } throws: {
    String(describing: $0) == "Cancelled"
  }
  let left = try Runner.run(shell("pgrep -fx 'sleep 300' || echo none", Data(), 30))
  #expect(left.output.trimmingCharacters(in: .whitespacesAndNewlines) == "none")
}
@Test func aStartHeldByTailscaleOffersTheLinkThenCarriesOn() async throws {
  let machine = try Machine(shell: "/bin/sh")
  let held = Mutex(true)
  let banner =
    "printf '%s\\n' '# Tailscale SSH requires an additional check.' '# To authenticate, visit: https://login.tailscale.com/a/abc123' >&2; sleep 2\n"
  // As ssh does: the banner on standard error before the command runs, on the
  // first connection only.
  let shell: Remote.Shell = { script, input, timeout in
    var command = machine.run(script, input, timeout)
    if held.withLock({ $0 }) {
      held.withLock { $0 = false }
      command.arguments[1] = banner + script
    }
    return command
  }
  let links = Mutex([String?]())
  let log = OutputBuffer()
  try await blocking {
    try Remote.run(
      script: "echo switched", job: RemoteJob(ssh: "test"), shell: shell, timeout: 60,
      cancel: Cancellation(), signIn: { url in links.withLock { $0.append(url?.absoluteString) } },
      output: log.append)
  }.value
  #expect(links.withLock { $0 } == ["https://login.tailscale.com/a/abc123", nil])
  #expect(log.text.contains("switched"))
}
@Test func aBuildPrintingThePromptOffersNoLink() async throws {
  let machine = try Machine(shell: "/bin/sh")
  let links = Mutex([String?]())
  // The rebuild's own output, on either stream, is the machine's, not ssh's.
  let script =
    "printf '%s\\n' '# Tailscale SSH requires an additional check.' '# To authenticate, visit: https://login.tailscale.com/a/abc123'; printf '%s\\n' '# Tailscale SSH requires an additional check.' '# To authenticate, visit: https://login.tailscale.com/a/abc123' >&2"
  try await blocking {
    try Remote.run(
      script: script, job: RemoteJob(ssh: "test"), shell: machine.run, timeout: 60,
      cancel: Cancellation(), signIn: { url in links.withLock { $0.append(url?.absoluteString) } },
      output: { _ in })
  }.value
  #expect(links.withLock { $0 }.isEmpty)
}

@Test func sharedPushFinishesBeforeIndependentRemoteRebuilds() async throws {
  let repo = try Repository()
  defer { repo.remove() }
  let one = try Machine(shell: "/bin/sh")
  let two = try Machine(shell: "/bin/sh")
  let origin = one.home.path + "/origin"
  _ = try Runner.git(repo.path, ["clone", "--bare", "-q", ".", origin])
  _ = try Runner.git(repo.path, ["remote", "add", "origin", origin])
  for machine in [one, two] {
    _ = try Runner.git(machine.home.path, ["clone", "-q", origin, "config"])
  }
  let fleet = try Fleet.parse(
    """
    version: 1
    repo: '\(repo.path)'
    machines:
      one: {ssh: one, sync: {preset: custom, repo: '\(one.home.path)/config', command: 'echo building; \(one.gate)'}}
      two: {ssh: two, sync: {preset: custom, repo: '\(two.home.path)/config', command: 'echo done'}}
    """)
  let finishPush = DispatchSemaphore(value: 0)
  let first = blocking {
    try Deployment.run(
      Deployment.plan(.sync, fleet: fleet, name: "one"), cancel: Cancellation(),
      shell: { _ in one.run }
    ) { text in
      one.log.append(text)
      if text.contains("Nothing to push") {
        #expect(finishPush.wait(timeout: .now() + 30) == .success)
      }
    }
  }
  defer {
    finishPush.signal()
    one.release()
  }
  try await one.said("Nothing to push")
  let second = blocking {
    try Deployment.run(
      Deployment.plan(.sync, fleet: fleet, name: "two"), cancel: Cancellation(),
      shell: { _ in two.run }, output: two.log.append)
  }
  try await two.said("Waiting for the local checkout")
  finishPush.signal()
  try await one.said("building")
  try await two.said("done")
  try await second.value
  one.release()
  try await first.value
}
