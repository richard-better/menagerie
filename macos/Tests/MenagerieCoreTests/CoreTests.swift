import Foundation
import Network
import Testing

@testable import MenagerieCore

@Test func fleetValidation() throws {
  let example = try String(contentsOfFile: "../examples/fleet.yaml", encoding: .utf8)
  let fleet = try Fleet.parse(example)
  #expect(
    fleet.order == ["my-mac", "home-server", "homeassistant", "phone"])
  #expect(fleet.machines["phone"]?.device == .phone)
  #expect(throws: (any Error).self) { try Fleet.parse("version: 2") }
  #expect {
    try Fleet.parse("version: 1\nmachines:\n  a:\n    rol: typo")
  } throws: {
    String(describing: $0) == "Unknown field rol on line 4"
  }
  #expect(throws: (any Error).self) {
    try Fleet.parse("version: 1\nmachines: { a: { sync: { preset: custom } } }")
  }
  #expect(
    try Fleet.parse(#"{"version":1,"machines":{"box":{}}}"#).machines["box"]?.device == .other)
  #expect(expandHome("~user/file") == "~user/file")
}
@Test func revisionsAndCounts() throws {
  #expect(Revision.isValid("abc1234"))
  #expect(!Revision.isValid("--output=bad"))
  #expect(!Revision.isValid("ééééé"))
  #expect(try Counts.parse("4\t2\n") == Counts(ahead: 2, behind: 4))
  #expect(throws: (any Error).self) { try Counts.parse("-1 2") }
  #expect(MachineStatus.inSync(dirty: true).needsSync)
  #expect(!MachineStatus.online.needsSync)
}
@Test func boundedCommandsAndCancellation() async throws {
  let result = try Runner.run(
    Command("/bin/sh", ["-c", "cat"], input: Data(repeating: 65, count: 100000)))
  #expect(result.status == 0)
  #expect(result.output.count == 100000)
  #expect(throws: (any Error).self) {
    try Runner.run(Command("/bin/sh", ["-c", "trap '' TERM; sleep 30 & wait"], timeout: 0.1))
  }
  let cancel = Cancellation()
  cancel.cancel()
  #expect(throws: (any Error).self) {
    try Runner.run(Command("/bin/echo", ["never"]), cancel: cancel)
  }
}
struct Repository {
  let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
  init() throws {
    try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
    _ = try Runner.git(path, ["init", "-q", "-b", "main"])
    for (key, value) in [
      ("commit.gpgsign", "false"), ("user.name", "Test"), ("user.email", "test@example.com"),
    ] { _ = try Runner.git(path, ["config", key, value]) }
    _ = try Runner.git(path, ["commit", "-q", "--allow-empty", "-m", "initial"])
  }
  func write(_ name: String, _ text: String) throws {
    try text.write(toFile: path + "/" + name, atomically: true, encoding: .utf8)
  }
  func remove() { try? FileManager.default.removeItem(atPath: path) }
}
@Test func secretAndSymlinkSafety() throws {
  let repo = try Repository()
  defer { repo.remove() }
  try repo.write(".env", "HIDDEN")
  try repo.write("ordinary.txt", "visible")
  try FileManager.default.createSymbolicLink(
    atPath: repo.path + "/link", withDestinationPath: repo.path + "/.env")
  try FileManager.default.createSymbolicLink(
    atPath: repo.path + "/parent", withDestinationPath: repo.path)
  #expect(Commit.smallText(repo: repo.path, path: "link") == nil)
  #expect(Commit.smallText(repo: repo.path, path: "parent/.env") == nil)
  #expect(Commit.smallText(repo: repo.path, path: "../.env") == nil)
  let input = try Commit.draftInput(repo: repo.path, changes: Commit.changes(repo: repo.path))
  #expect(!input.text.contains("HIDDEN"))
  #expect(input.text.contains("visible"))
  #expect(input.withheld == [".env"])
  for name in ["id_ed25519", "SECRET.txt", "foo.pem", "credentials.json", ".env.local"] {
    #expect(Commit.looksSecret(name))
  }
  #expect(Commit.cleanMessage("```\n\"fix: example\"\n```") == "fix: example")
}
@Test func literalPathspecCommitPreservesOtherStagedFiles() throws {
  let repo = try Repository()
  defer { repo.remove() }
  let remote = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
  defer { try? FileManager.default.removeItem(atPath: remote) }
  _ = try Runner.run(Command("/usr/bin/git", ["init", "--bare", "-q", remote])).checked()
  _ = try Runner.git(repo.path, ["remote", "add", "origin", remote])
  _ = try Runner.git(repo.path, ["push", "-q", "origin", "main"])
  try repo.write("a[1].txt", "one")
  try repo.write("a1.txt", "two")
  _ = try Runner.git(repo.path, ["add", "a1.txt"])
  _ = try Commit.commitAndPush(
    repo: repo.path, branch: "main", paths: ["a[1].txt"], message: "test: literal path")
  let committed = try Runner.git(repo.path, ["show", "--format=", "--name-only", "HEAD"])
  #expect(committed.trimmingCharacters(in: .whitespacesAndNewlines) == "a[1].txt")
  #expect(try Runner.git(repo.path, ["diff", "--cached", "--name-only"]).contains("a1.txt"))
}
@Test func syncPlansBuildCommitsAndSeparateRoot() throws {
  let fleet = try Fleet.parse(
    """
    version: 1
    repo: /tmp/checkout
    machines:
      local:
        agent: http://localhost:9184
        sync: { preset: nix-darwin, repo: /tmp/checkout }
      remote:
        ssh: user@host
        sync: { preset: home-manager, repo: ~/config }
    """)
  let local = try Deployment.plan(.sync, fleet: fleet, name: "local")
  #expect(local.count == 3)
  #expect(local.last?.administrator == true)
  #expect(local.last?.command.arguments.last?.contains("?ref=refs/heads/main#local") == true)
  #expect(local[1].command.arguments.last?.contains("merge --ff-only") == true)
  let commit = "0123456789abcdef0123456789abcdef01234567"
  let build = try Deployment.plan(.build(commit: commit), fleet: fleet, name: "local")
  #expect(build.count == 2 && build.last?.administrator == true)
  #expect(
    build.last?.command.arguments.last?.contains("?ref=refs/heads/main&rev=\(commit)#local")
      == true)
  let remoteBuild = try Deployment.plan(.build(commit: commit), fleet: fleet, name: "remote")
  #expect(remoteBuild.count == 1)
  #expect(remoteBuild[0].remote?.script.contains("merge --ff-only") == true)
  #expect(remoteBuild[0].remote?.script.contains("?rev=\(commit)") == true)
  #expect(throws: (any Error).self) {
    try Deployment.plan(.build(commit: "main; rm -rf ~"), fleet: fleet, name: "remote")
  }
  let remote = try Deployment.plan(.sync, fleet: fleet, name: "remote")
  #expect(remote.last?.remote?.ssh == "user@host")
  #expect(remote.last?.remote?.script.contains("?rev=") == true)
  // A fish login shell exports nix's guard, which would keep nix off PATH.
  let start = RemoteScripts.start(RemoteJob(ssh: "user@host").id)
  #expect(start.contains("env -u __ETC_PROFILE_NIX_SOURCED sh -l ") && !start.contains("\\"))
  // Nothing on the machine hangs on the connection: no terminal is asked for.
  let ssh = Remote.ssh("user@host")("true", Data(), 30)
  #expect(ssh.program == "/usr/bin/ssh" && !ssh.arguments.contains("-tt"))
  #expect(ssh.arguments.suffix(3) == ["--", "user@host", "sh -c 'true'"])
  #expect(!remote.last!.command.arguments.joined().contains("git pull"))
}

@Test func apcIsRefusedAcrossChunksWithoutBuffering() {
  var filter = TerminalFilter()
  #expect(String(decoding: filter.filter(Array("hello\u{1b}".utf8)[...]), as: UTF8.self) == "hello")
  #expect(filter.filter(Array("_Gpayload".utf8)[...]).isEmpty)
  #expect(filter.filter(Array(repeating: 65, count: 1_000_000)[...]).isEmpty)
  #expect(filter.filter([0x1b][...]).isEmpty)
  #expect(String(decoding: filter.filter(Array("\\world".utf8)[...]), as: UTF8.self) == "world")
}
@Test func dirtyTreeFastForwardIgnoresPullRebase() throws {
  let repo = try Repository()
  defer { repo.remove() }
  let remote = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
  defer { try? FileManager.default.removeItem(atPath: remote) }
  _ = try Runner.run(Command("/usr/bin/git", ["clone", "--bare", "-q", repo.path, remote]))
    .checked()
  _ = try Runner.git(repo.path, ["remote", "add", "origin", remote])
  _ = try Runner.git(repo.path, ["config", "pull.rebase", "true"])
  try repo.write("dirty.txt", "do not deploy")
  let fleet = try Fleet.parse(
    """
    version: 1
    machines:
      local:
        agent: http://localhost:9184
        sync: {preset: custom, repo: '\(repo.path)', command: 'git rev-parse HEAD'}
    """)
  var steps = try Deployment.plan(.sync, fleet: fleet, name: "local")
  steps[0].command.environment = ProcessInfo.processInfo.environment.merging(
    ["XDG_STATE_HOME": remote + "/state"]
  ) { $1 }
  #expect(try Runner.run(steps[0].command).status == 0)
  #expect(try String(contentsOfFile: repo.path + "/dirty.txt", encoding: .utf8) == "do not deploy")
}
@Test func pushRebasesWithoutMergeCommits() throws {
  let repo = try Repository()
  defer { repo.remove() }
  let origin = try Repository()
  defer { origin.remove() }
  let remote = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
  defer { try? FileManager.default.removeItem(atPath: remote) }
  _ = try Runner.run(Command("/usr/bin/git", ["clone", "--bare", "-q", repo.path, remote]))
    .checked()
  _ = try Runner.git(repo.path, ["remote", "add", "origin", remote])
  _ = try Runner.git(origin.path, ["remote", "add", "origin", remote])
  _ = try Runner.git(origin.path, ["fetch", "-q", "origin", "main"])
  _ = try Runner.git(origin.path, ["reset", "--hard", "FETCH_HEAD"])
  try origin.write("remote", "remote")
  _ = try Runner.git(origin.path, ["add", "."])
  _ = try Runner.git(origin.path, ["commit", "-q", "-m", "remote"])
  _ = try Runner.git(origin.path, ["push", "-q", "origin", "main"])
  try repo.write("local", "local")
  _ = try Commit.commitAndPush(repo: repo.path, branch: "main", paths: ["local"], message: "local")
  #expect(
    try Runner.git(repo.path, ["rev-list", "--count", "HEAD"]).trimmingCharacters(
      in: .whitespacesAndNewlines) == "3")
  #expect(try Runner.git(repo.path, ["rev-list", "--merges", "HEAD"]).isEmpty)
}
@Test func apcFilterPreservesUnicodeContinuationBytes() {
  var filter = TerminalFilter()
  let text = "你好 🐾 日本語"
  var output: [UInt8] = []
  for byte in text.utf8 { output += filter.filter([byte][...]) }
  #expect(String(decoding: output, as: UTF8.self) == text)
}
private func report(
  version: Int = 1, revision: String = "abcdef1234", probeError: String? = nil,
  temperature: Double? = nil, generations: [(UInt64, String)]? = nil
)
  throws -> AgentStatus
{
  let empty: [String: Any] = ["value": NSNull(), "at": NSNull(), "every_s": 10, "error": NSNull()]
  var probes = Dictionary(
    uniqueKeysWithValues: [
      "load", "memory", "disk", "battery", "temperature", "system", "revision",
    ].map { ($0, empty) })
  var value: [String: Any] = ["rev": revision, "dirty": false, "source": "nix-darwin"]
  if let generations {
    value["generations"] = generations.map { ["number": $0.0, "rev": $0.1, "dirty": false] }
  }
  probes["revision"] = [
    "value": value, "at": 1000, "every_s": 10, "error": probeError as Any? ?? NSNull(),
  ]
  if let temperature {
    probes["temperature"] = [
      "value": ["celsius": temperature], "at": 1000, "every_s": 10, "error": NSNull(),
    ]
  }
  let json: [String: Any] = [
    "version": version, "host": "local", "agent": ["version": "1", "now": 1000], "probes": probes,
  ]
  return try JSONDecoder().decode(
    AgentStatus.self, from: JSONSerialization.data(withJSONObject: json))
}
@Test func protocolAndStaleness() throws {
  #expect(try report().loadHistory.isEmpty)
  #expect(throws: (any Error).self) { try report(version: 99) }
  #expect(throws: (any Error).self) { try report(revision: "--upload-pack=bad") }
  #expect(try report().probes.revision.value?.generations.isEmpty == true)
  let listed = try report(generations: [(4, "abcdef1"), (5, "abcdef1234")])
  #expect(listed.probes.revision.value?.generations.map(\.number) == [4, 5])
  #expect(throws: (any Error).self) { try report(generations: [(4, "--upload-pack=bad")]) }
  let machine = try Fleet.parse(
    "version: 1\nmachines: { local: { agent: 'http://localhost:9184' } }"
  ).machines["local"]!
  let now = Date()
  let observation = LiveReport(report: try report(), received: now)
  #expect(observation.status(machine: machine, drift: [:], now: now) == .online)
  #expect(
    observation.status(
      machine: machine, drift: ["abcdef1234": Counts(ahead: 0, behind: 0)], now: now)
      == .inSync(dirty: false))
  #expect(
    observation.status(
      machine: machine, drift: ["abcdef1234": Counts(ahead: 1, behind: 2)], now: now)
      == .drift(ahead: 1, behind: 2, dirty: false))
  #expect(
    observation.status(machine: machine, drift: [:], now: now.addingTimeInterval(36)) == .offline)
  let failed = LiveReport(report: try report(probeError: "unreadable"), received: now)
  #expect(
    failed.status(machine: machine, drift: ["abcdef1234": Counts(ahead: 0, behind: 0)], now: now)
      == .online)
}

/// The agent reads what the machine runs only every few seconds, so its first
/// report after a rebuild can still name the commit before it.
@Test func aRebuildOutdatesTheDriftReadBeforeIt() throws {
  let machine = try Fleet.parse(
    "version: 1\nmachines: { local: { agent: 'http://localhost:9184' } }"
  ).machines["local"]!
  let received = Date()
  // Read as the report was made, by the machine's own clock.
  let observation = LiveReport(report: try report(), received: received)
  #expect(observation.revisionRead == received)
  let status = { (rebuilt: Date?) in
    observation.status(
      machine: machine, drift: ["abcdef1234": Counts(ahead: 0, behind: 1)], rebuilt: rebuilt,
      now: received)
  }
  let behind = MachineStatus.drift(ahead: 0, behind: 1, dirty: false)
  #expect(status(nil) == behind)
  #expect(status(received.addingTimeInterval(-1)) == behind)
  #expect(status(received.addingTimeInterval(1)) == .online)

  // Two times no machine has, whose difference is no integer.
  let absurd = try JSONDecoder().decode(
    AgentStatus.self,
    from: Data(
      """
      {"version":1,"host":"h","agent":{"version":"1","now":9223372036854775807},"probes":{
        "load":{"every_s":1},"memory":{"every_s":1},"disk":{"every_s":1},"battery":{"every_s":1},
        "temperature":{"every_s":1},"system":{"every_s":1},
        "revision":{"every_s":1,"at":-9223372036854775808}}}
      """.utf8))
  #expect(LiveReport(report: absurd, received: received).revisionRead != nil)
}
@Test func draftingUsesOnlyStandardOutput() throws {
  let repo = try Repository()
  defer { repo.remove() }
  #expect(
    try Commit.draft(
      command: "echo warning >&2; printf '\"fix: correct message\"\\nignored'", repo: repo.path,
      input: "diff") == "fix: correct message")
}

@Test func extremeProbeTimestampsDoNotOverflow() throws {
  let probe = try JSONDecoder().decode(
    Probe<Load>.self,
    from: Data(#"{"value":null,"at":-9223372036854775808,"every_s":4294967295,"error":null}"#.utf8))
  #expect(!probe.isFresh(now: Int64.max))
  #expect(throws: (any Error).self) { try report(temperature: 1e100) }
  #expect(throws: (any Error).self) { try report(temperature: -300) }
}
@Test func untrackedLineCountsIncludeBlankLines() throws {
  let repo = try Repository()
  defer { repo.remove() }
  try repo.write("new.txt", "one\n\nthree\n")
  try repo.write("empty.txt", "")
  let changes = try Commit.changes(repo: repo.path)
  #expect(changes.first { $0.path == "new.txt" }?.lines?.added == 3)
  #expect(changes.first { $0.path == "empty.txt" }?.lines?.added == 0)
}
@Test(arguments: [
  ("http://127.0.0.1:9184", true), ("http://127.12.34.56:9184", true),
  ("http://localhost:9184", true), ("http://user@[::1]:9184/x", true),
  ("http://127.example.com:9184", false), ("http://127.0.0.1.example.com", false),
  ("http://10.0.0.1:9184", false),
])
func localDetectionRequiresAnActualLoopbackAddress(url: String, expected: Bool) throws {
  let fleet = try Fleet.parse("version: 1\nmachines: { remote: { agent: '\(url)' } }")
  #expect(Deployment.isLocal("remote", fleet.machines["remote"]!, hostname: "this-mac") == expected)
}
@Test func aForwardedAgentWithAnSSHDestinationStaysRemote() throws {
  let fleet = try Fleet.parse(
    """
    version: 1
    machines:
      forwarded: { agent: 'http://localhost:9185', ssh: user@remote, sync: { preset: nixos } }
      this-mac: { agent: 'http://localhost:9184', ssh: user@this-mac }
    """)
  let forwarded = fleet.machines["forwarded"]!
  #expect(!Deployment.isLocal("forwarded", forwarded, hostname: "this-mac"))
  #expect(Deployment.isLocal("this-mac", fleet.machines["this-mac"]!, hostname: "This-Mac"))
  let steps = try Deployment.plan(.sync, fleet: fleet, name: "forwarded")
  #expect(steps.last?.remote?.ssh == "user@remote")
  #expect(steps.last?.administrator == false)
}
@Test func thisMacsNameIsItsShortHostName() {
  #expect(!Deployment.hostname.isEmpty && !Deployment.hostname.contains("."))
}
@Test func pastedCommitMessagesStayOnOneLine() {
  #expect(Commit.oneLine("a\nb\tc") == "a b c")
  #expect(Commit.oneLine("fix: 界\r\nbody") == "fix: 界  body")
}
@Test func driftLabelsDropZeroDirections() {
  #expect(MachineStatus.drift(ahead: 0, behind: 4, dirty: false).label == "↓4")
  #expect(MachineStatus.drift(ahead: 2, behind: 0, dirty: false).label == "↑2")
  #expect(MachineStatus.drift(ahead: 2, behind: 4, dirty: false).label == "↑2 ↓4")
}

@Test func conflictingCommitsAbortRebaseAndRetainTheLocalCommit() throws {
  let repo = try Repository()
  defer { repo.remove() }
  try repo.write("setting", "base\n")
  _ = try Runner.git(repo.path, ["add", "."])
  _ = try Runner.git(repo.path, ["commit", "-qm", "base"])
  let origin = try Repository()
  defer { origin.remove() }
  let remote = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
  defer { try? FileManager.default.removeItem(atPath: remote) }
  _ = try Runner.run(Command("/usr/bin/git", ["clone", "--bare", "-q", repo.path, remote]))
    .checked()
  for path in [repo.path, origin.path] {
    _ = try Runner.git(path, ["remote", "add", "origin", remote])
  }
  _ = try Runner.git(origin.path, ["fetch", "-q", "origin", "main"])
  _ = try Runner.git(origin.path, ["reset", "--hard", "FETCH_HEAD"])
  try origin.write("setting", "remote\n")
  _ = try Runner.git(origin.path, ["commit", "-qam", "remote"])
  _ = try Runner.git(origin.path, ["push", "-q", "origin", "main"])
  try repo.write("setting", "local\n")
  #expect(throws: (any Error).self) {
    try Commit.commitAndPush(repo: repo.path, branch: "main", paths: ["setting"], message: "local")
  }
  #expect(try Runner.git(repo.path, ["show", "HEAD:setting"]) == "local\n")
  #expect(try Runner.git(repo.path, ["rev-list", "--merges", "HEAD"]).isEmpty)
  #expect(!FileManager.default.fileExists(atPath: repo.path + "/.git/rebase-merge"))
  #expect(!FileManager.default.fileExists(atPath: repo.path + "/.git/rebase-apply"))
}

@Test func telemetryExpiresAtTheOfflineBoundary() throws {
  let now = Date()
  let observation = LiveReport(report: try report(temperature: 72), received: now)
  let machine = try Fleet.parse("version: 1\nmachines: {test: {agent: 'http://localhost:9184'}}")
    .machines["test"]!
  #expect(
    observation.freshReport(now: now.addingTimeInterval(34.999))?.probes.temperature.value?.celsius
      == 72)
  #expect(
    observation.status(machine: machine, drift: [:], now: now.addingTimeInterval(34.999)) == .online
  )
  #expect(observation.freshReport(now: now.addingTimeInterval(35)) == nil)
  #expect(
    observation.status(machine: machine, drift: [:], now: now.addingTimeInterval(35)) == .offline)
  #expect(LiveReport(report: try report()).freshReport(now: now) == nil)
}

@Test func gitHistoryParsesRecordsAndSkipsMalformedOnes() {
  let a = String(repeating: "a", count: 40)
  let b = String(repeating: "b", count: 40)
  let c = String(repeating: "c", count: 40)
  let text =
    "\(a)\u{1f}\(b) \(c)\u{1f}1700000000\u{1f}feat: merge: keep colons\u{1e}\n"
    + "\(b)\u{1f}\u{1f}1690000000\u{1f}chore: root\u{1e}\n" + "nothex\u{1f}\u{1f}1\u{1f}bad\u{1e}"
  let commits = GitHistory.parse(text)
  #expect(commits.map(\.hash) == [a, b])
  #expect(commits[0].parents == [b, c] && commits[0].subject == "feat: merge: keep colons")
  #expect(commits[1].parents.isEmpty)
  #expect(commits[0].date == Date(timeIntervalSince1970: 1_700_000_000))
}

@Test func gitHistoryLoadsAroundUpstreamHeadAndMachineRevisions() throws {
  let repo = try Repository()
  defer { repo.remove() }
  let rev = { try Runner.git(repo.path, ["rev-parse", "HEAD"]).trimmingCharacters(in: .newlines) }
  let machine = try rev()
  _ = try Runner.git(repo.path, ["commit", "-q", "--allow-empty", "-m", "feat: second"])
  _ = try Runner.git(repo.path, ["update-ref", "refs/remotes/origin/main", "HEAD"])
  let upstream = try rev()
  _ = try Runner.git(repo.path, ["commit", "-q", "--allow-empty", "-m", "fix: local"])
  let head = try rev()
  let history = try GitHistory.load(
    repo: repo.path, branch: "main", upstream: "origin/main", revisions: [machine])
  #expect(history.commits.map(\.subject) == ["fix: local", "feat: second", "initial"])
  #expect(history.upstream == upstream && history.head == head)
  #expect(history.commits.last?.hash == machine && history.commits[0].parents == [upstream])
  let missing = try GitHistory.load(
    repo: repo.path, branch: "main", upstream: "origin/absent", revisions: [])
  #expect(missing.upstream == nil && missing.head == head && missing.commits.count == 3)
}
@Test func logsShowWhatATerminalWouldLeaveOnScreen() {
  var log = LogText()
  log.append("\u{1b}[34;1mbuilding\u{1b}[0m foo\r\n")
  // Progress rewrites its line, and a sequence may arrive in two chunks.
  log.append("[1/3] copied\r[2/3] copied\u{1b}[K\r\u{1b}[3")
  log.append("2m[3/3]\u{1b}[0m copied\n")
  log.append("\u{1b}]0;title\u{07}done\u{1b}(B\u{08}\n\ttabbed é\r")
  #expect(log.text == "building foo\n[3/3] copied\ndone\n\ttabbed é")
  log.append("\n")
  #expect(log.text.hasSuffix("tabbed é\n"))
  let buffer = OutputBuffer()
  for index in 0..<2500 { buffer.append("line \(index)\n") }
  #expect(buffer.text.split(separator: "\n").count <= 2000 && buffer.text.contains("line 2499"))
}

@Test func aScreenIsAtTheMachineUnlessTheFleetSaysOtherwise() throws {
  let fleet = try Fleet.parse(
    """
    version: 1
    machines:
      studio: { agent: 'http://localhost:9184' }
      server: { ssh: me@server, agent: 'http://other:9184' }
      odd: { ssh: 'ssh://you@odd.ts.net:2222', screen: { port: 5901, user: guest } }
      agentonly: { agent: 'http://box.ts.net:9184' }
      moved: { ssh: me@moved, screen: { host: 100.64.0.9 } }
      phone: { device: phone }
    """)
  let address = { (name: String) in ScreenAddress(fleet.machines[name]!, name: name) }
  #expect(address("studio") == ScreenAddress(host: "studio"))
  #expect(address("server") == ScreenAddress(host: "server", user: "me"))
  #expect(address("odd") == ScreenAddress(host: "odd.ts.net", port: 5901, user: "guest"))
  #expect(address("agentonly") == ScreenAddress(host: "box.ts.net"))
  #expect(address("moved") == ScreenAddress(host: "100.64.0.9", user: "me"))
  #expect(address("phone") == nil)
  #expect(throws: FleetError.self) {
    try Fleet.parse("version: 1\nmachines: { a: { screen: { prot: 1 } } }")
  }
}

@Test func aScreenAnswersOnlyWhereOneIsShared() async throws {
  func listen(saying greeting: String) async throws -> (NWListener, UInt16) {
    let listener = try NWListener(using: .tcp, on: .any)
    listener.newConnectionHandler = { connection in
      connection.start(queue: .global())
      connection.send(content: Data(greeting.utf8), completion: .contentProcessed { _ in })
    }
    let port = await withCheckedContinuation { ready in
      listener.stateUpdateHandler = { state in
        if case .ready = state { ready.resume(returning: listener.port?.rawValue ?? 0) }
      }
      listener.start(queue: .global())
    }
    return (listener, port)
  }
  let (screen, screenPort) = try await listen(saying: "RFB 003.008\n")
  let (web, webPort) = try await listen(saying: "HTTP/1.1 200 OK\r\n")
  let (silent, silentPort) = try await listen(saying: "")
  defer { for listener in [screen, web, silent] { listener.cancel() } }
  #expect(await ScreenAddress(host: "127.0.0.1", port: screenPort).answers())
  #expect(await !ScreenAddress(host: "127.0.0.1", port: webPort).answers())
  #expect(
    await !ScreenAddress(host: "127.0.0.1", port: silentPort).answers(within: .milliseconds(200)))
}
