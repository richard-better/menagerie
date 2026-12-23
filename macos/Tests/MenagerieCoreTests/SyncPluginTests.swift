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
    script.components(separatedBy: "rev=$(git rev-parse HEAD) || exit 1\n").last)
  let result = try Runner.run(Command("/bin/sh", ["-c", commands]))
  #expect(result.status == 1 && result.output.isEmpty)
  #expect(!script.contains("\\"))
}

@Test func aPluginOffersOnlyWhatItCanDo() throws {
  let dots = try plugin(#"{"apply": [["true"]]}"#)
  #expect(throws: FleetError.self) { try dots.steps(.rollback(to: 1)) }
  #expect(throws: FleetError.self) { try dots.steps(.build(commit: "0123456")) }
  #expect(throws: (any Error).self) { try plugin(#"{"apply": [[]]}"#) }
}

@Test func asRootOnThisMacCommandsRunAsTheyAre() throws {
  let system = try plugin(
    #"{"apply": [["./go.sh", "{repo}"], ["tool", "{branch}"]], "root": true, "path": "/opt/tools"}"#,
    scripts: ["./go.sh": "true"])
  let fleet = try Fleet.parse(
    "version: 1\nmachines: {box: {agent: 'http://localhost:9184', sync: {preset: dots, repo: /config}}}"
  )
  let steps = try Deployment.plan(.sync, fleet: fleet, name: "box", plugins: ["dots": system])
  #expect(steps.map(\.administrator) == [false, true, true, false])
  #expect(steps[1].command.arguments == ["-c", "true", "./go.sh", "/config"])
  #expect(steps[2].command.program == "/opt/tools/tool" && steps[2].command.arguments == ["main"])
  let blind = try plugin(#"{"apply": [["/bin/echo", "{rev}"]], "root": true}"#)
  #expect(throws: FleetError.self) {
    try Deployment.plan(.sync, fleet: fleet, name: "box", plugins: ["dots": blind])
  }
}

@Test func aSyncsNameMustBeAPlugins() {
  #expect(throws: FleetError.self) {
    try Fleet.parse("version: 1\nmachines: {a: {sync: {preset: '../x'}}}")
  }
}
