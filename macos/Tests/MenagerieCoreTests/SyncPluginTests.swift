import Foundation
import Testing

@testable import MenagerieCore

private func plugin(_ sync: String, scripts: [String: String] = [:]) throws -> SyncPlugin {
  SyncPlugin(
    id: "dots",
    definition: try JSONDecoder().decode(SyncPlugin.Definition.self, from: Data(sync.utf8)),
    scripts: scripts)
}

@Test func menageriesOwnSyncsArePlugins() {
  #expect(Set(SyncPlugin.builtIn.keys) == ["nix-darwin", "nixos", "home-manager"])
  #expect(SyncPlugin.builtIn.values.allSatisfy { $0.definition.rollback != nil })
}

@Test func aPluginsScriptRunsWithItsValuesAndLeavesTheCommit() throws {
  let repo = try Repository()
  defer { repo.remove() }
  let origin = repo.path + "-origin.git"
  let state = repo.path + "-state"
  defer {
    for path in [origin, state] { try? FileManager.default.removeItem(atPath: path) }
  }
  _ = try Runner.run(Command("/usr/bin/git", ["clone", "--bare", "-q", repo.path, origin]))
    .checked()
  _ = try Runner.git(repo.path, ["remote", "add", "origin", origin])
  let dots = try plugin(
    #"{"apply": [["echo", "a 'b' $HOME {x}"], ["./apply.sh", "{repo}", "{rev}", "it's {machine}"]]}"#,
    scripts: ["./apply.sh": "printf '%s|' \"$0\" \"$@\"\n"])
  let fleet = try Fleet.parse(
    "version: 1\nmachines: {box: {agent: 'http://localhost:9184', sync: {preset: dots, repo: '\(repo.path)'}}}"
  )
  #expect(throws: FleetError.self) { try Deployment.plan(.sync, fleet: fleet, name: "box") }
  var steps = try Deployment.plan(.sync, fleet: fleet, name: "box", plugins: ["dots": dots])
  #expect(steps.count == 1 && !steps[0].administrator)
  steps[0].command.environment = ProcessInfo.processInfo.environment.merging(
    ["XDG_STATE_HOME": state]
  ) { $1 }
  let output = OutputBuffer()
  try Deployment.run(steps, cancel: Cancellation(), output: { output.append($0) })
  let head = try Runner.git(repo.path, ["rev-parse", "HEAD"])
  let commit = head.trimmingCharacters(in: .whitespacesAndNewlines)
  #expect(output.text.contains("a 'b' $HOME {x}\n"))
  // The checkout's own path, past the link macOS has at /var.
  #expect(
    output.text.contains("./apply.sh|/private\(repo.path)|\(commit)|it's box|"),
    Comment(rawValue: output.text))
  #expect(try String(contentsOfFile: state + "/menagerie/deployed", encoding: .utf8) == head)
}

@Test func aFailedSyncLeavesNoCommit() throws {
  let dots = try plugin(#"{"apply": [["false"], ["echo", "never"]]}"#)
  let fleet = try Fleet.parse("version: 1\nmachines: {box: {ssh: me@box, sync: {preset: dots}}}")
  let script = try RebuildScript.remote(.sync, fleet: fleet, name: "box", plugins: ["dots": dots])
  let commands = try #require(
    script.components(separatedBy: "dirty=$(git status --porcelain) || exit 1\n").last)
  let result = try Runner.run(Command("/bin/sh", ["-c", commands]))
  #expect(result.status == 1 && result.output.isEmpty)
  #expect(!script.contains("\\"))
}

@Test func whatIsNotCommittedIsRecordedAsSuch() throws {
  let repo = try Repository()
  defer { repo.remove() }
  try repo.write("edited", "not committed")
  let state = repo.path + "-state"
  defer { try? FileManager.default.removeItem(atPath: state) }
  for (sync, ending) in [
    (#"{"apply": [["true"]]}"#, "-dirty\n"),
    (#"{"apply": [["true"]], "any_commit": true}"#, "\n"),
  ] {
    let fleet = try Fleet.parse("version: 1\nmachines: {box: {ssh: me@box, sync: {preset: dots}}}")
    let script = try RebuildScript.remote(
      .sync, fleet: fleet, name: "box", plugins: ["dots": plugin(sync)])
    let start = try #require(script.range(of: "\nrev=$(git rev-parse HEAD)")?.lowerBound)
    var command = Command("/bin/sh", ["-c", String(script[start...])], directory: repo.path)
    command.environment = ProcessInfo.processInfo.environment.merging(["XDG_STATE_HOME": state]) {
      $1
    }
    _ = try Runner.run(command).checked()
    let recorded = try String(contentsOfFile: state + "/menagerie/deployed", encoding: .utf8)
    let head = try Runner.git(repo.path, ["rev-parse", "HEAD"]).dropLast()
    #expect(recorded == head + ending)
  }
}

/// The example's own script, with a `docker` that only takes its time.
@Test func theComposeExampleTimesItsWork() throws {
  let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: folder) }
  let docker = folder.appending(path: "docker")
  try Data("#!/bin/sh\nsleep 0.2\necho \"docker $*\"\n".utf8).write(to: docker)
  try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: docker.path)
  let example = URL(filePath: #filePath).appending(path: "../../../../examples/plugins/compose")
    .standardized
  struct Manifest: Decodable { var sync: SyncPlugin.Definition }
  let manifest = try JSONDecoder().decode(
    Manifest.self, from: Data(contentsOf: example.appending(path: "plugin.json")))
  let compose = SyncPlugin(
    id: "compose", definition: manifest.sync,
    scripts: [
      "./apply.sh": try String(contentsOf: example.appending(path: "apply.sh"), encoding: .utf8)
    ])
  var command = Command("/bin/sh", ["-c", try compose.shell(compose.steps(.sync), values: [:])])
  command.environment = ["PATH": folder.path + ":/usr/bin:/bin"]
  let output = OutputBuffer()
  _ = try Runner.run(command, cancel: Cancellation(), output: { output.append($0) }).checked()
  output.finish()
  let spans = output.trace.spans
  #expect(
    spans.map(\.name) == ["Pull images", "Build images", "Start services", "Wait until healthy"])
  #expect(spans.map(\.work) == [.download, .build, .deploy, .check])
  #expect(spans.allSatisfy { $0.kind == .task && $0.duration(at: .now) >= 0.15 })
  #expect(output.text.hasPrefix("Pull images...\ndocker compose pull --quiet\nBuild images...\n"))
}

@Test func aSettingIsOneArgumentWhateverIsInIt() throws {
  var dots = try plugin(
    #"{"apply": [["printf", "[%s]", "to={settings.host}", "{settings.other}"]]}"#)
  dots.settings = ["host": "a'b $(touch x); {rev}", "other": "{settings.host}"]
  let script = try dots.shell(dots.steps(.sync), values: ["rev": "never"])
  let said = try Runner.run(Command("/bin/sh", ["-c", script])).checked()
  #expect(said == "[to=a'b $(touch x); {rev}][{settings.host}]")
}

@Test func aPluginOffersOnlyWhatItCanDo() throws {
  let dots = try plugin(#"{"apply": [["true"]]}"#)
  #expect(throws: FleetError.self) { try dots.steps(.rollback(to: 1)) }
  #expect(throws: FleetError.self) { try dots.steps(.build(commit: "0123456")) }
  #expect(throws: (any Error).self) { try plugin(#"{"apply": [[]]}"#) }
}

@Test func theOwnersPluginsAreRootOnlyElsewhere() throws {
  let system = try plugin(#"{"apply": [["tool", "{branch}"]], "root": true}"#)
  let fleet = try Fleet.parse(
    """
    version: 1
    machines:
      here: {agent: 'http://localhost:9184', sync: {preset: dots, repo: /config}}
      there: {ssh: me@there, sync: {preset: dots, repo: /config}}
    """)
  #expect(throws: FleetError.self) {
    try Deployment.plan(.sync, fleet: fleet, name: "here", plugins: ["dots": system])
  }
  let steps = try Deployment.plan(.sync, fleet: fleet, name: "there", plugins: ["dots": system])
  #expect(steps.last?.remote?.script.contains("sudo -n tool 'main'") == true)
}

@Test func aSyncsNameMustBeAPlugins() {
  #expect(throws: FleetError.self) {
    try Fleet.parse("version: 1\nmachines: {a: {sync: {preset: '../x'}}}")
  }
}
