import Foundation
import Testing

@testable import MenagerieCore

private let agent = ProcessInfo.processInfo.environment["MENAGERIE_TEST_AGENT"]

/// The chezmoi example with the real agent and chezmoi, on a repository and a
/// home folder of its own; see `macos/TESTING.md`.
@Test(.enabled(if: agent != nil)) func chezmoiSyncsOnceItIsTurnedOn() async throws {
  let repo = try Repository()
  defer { repo.remove() }
  let base = repo.path + "-chezmoi"
  defer { try? FileManager.default.removeItem(atPath: base) }
  let (home, state, plugins) = (base + "/home", base + "/state", base + "/config/menagerie/plugins")
  for folder in [home, plugins] {
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
  }
  let example = URL(filePath: #filePath).appending(path: "../../../../examples/plugins/chezmoi")
  let plugin = plugins + "/chezmoi"
  try FileManager.default.copyItem(atPath: example.standardized.path, toPath: plugin)
  _ = try Runner.run(Command("/bin/chmod", ["-R", "go-w", base])).checked()
  try repo.write("dot_greeting", "hello")
  _ = try Runner.git(repo.path, ["add", "."])
  _ = try Runner.git(repo.path, ["commit", "-q", "-m", "dotfiles"])
  _ = try Runner.run(
    Command("/usr/bin/git", ["clone", "--bare", "-q", repo.path, base + "/origin.git"])
  ).checked()
  _ = try Runner.git(repo.path, ["remote", "add", "origin", base + "/origin.git"])

  let environment = ProcessInfo.processInfo.environment.merging([
    "HOME": home, "XDG_CONFIG_HOME": base + "/config", "XDG_STATE_HOME": state,
  ]) { $1 }
  var store = LocalPlugins(agent: try #require(agent))
  store.environment = environment
  let fleet = try Fleet.parse(
    "version: 1\nmachines: {box: {agent: 'http://localhost:9184', sync: {preset: chezmoi, repo: '\(repo.path)'}}}"
  )
  func plan() async throws -> [DeploymentStep] {
    let on = try await store.list().compactMap(\.syncPlugin)
    return try Deployment.plan(
      .sync, fleet: fleet, name: "box",
      plugins: Dictionary(uniqueKeysWithValues: on.map { ($0.id, $0) }))
  }
  await #expect(throws: FleetError.self) { try await plan() }
  let shown = try #require(try await store.list().first { $0.id == "chezmoi" })
  #expect(!shown.info.on && shown.syncPlugin == nil && shown.info.syncs && !shown.info.runs)
  try await store.turnOn(shown)

  var steps = try await plan()
  for index in steps.indices { steps[index].command.environment = environment }
  let output = OutputBuffer()
  try Deployment.run(steps, cancel: Cancellation(), output: { output.append($0) })
  #expect(try String(contentsOfFile: home + "/.greeting", encoding: .utf8) == "hello")
  #expect(
    try String(contentsOfFile: state + "/menagerie/deployed", encoding: .utf8)
      == Runner.git(repo.path, ["rev-parse", "HEAD"]))

  await #expect(throws: (any Error).self) { try await store.set("host", of: "chezmoi", to: "a") }

  // Edited since: off again, and what was shown before cannot be turned on.
  try Data("#!/bin/sh\n".utf8).write(to: URL(filePath: plugin + "/new.sh"))
  await #expect(throws: FleetError.self) { try await plan() }
  await #expect(throws: (any Error).self) { try await store.turnOn(shown) }
  #expect(try await store.list().first { $0.id == "chezmoi" }?.info.changed == true)
}

/// What a paired iPhone gets from a real agent: the choices turned on, and none
/// once they are off.
@Test(.enabled(if: agent != nil)) func aPairedPhoneGetsTheChoicesTurnedOn() async throws {
  let base = FileManager.default.temporaryDirectory.appending(path: "phone-\(UUID())").path
  defer { try? FileManager.default.removeItem(atPath: base) }
  let plugins = base + "/config/menagerie/plugins"
  try FileManager.default.createDirectory(atPath: plugins, withIntermediateDirectories: true)
  let example = URL(filePath: #filePath).appending(
    path: "../../../../examples/plugins/nord-country")
  try FileManager.default.copyItem(
    atPath: example.standardized.path, toPath: plugins + "/nord-country")
  _ = try Runner.run(Command("/bin/chmod", ["-R", "go-w", base])).checked()
  let phone = PairedPhone(name: "phone", device: "1", fleet: base + "/fleet.yaml")
  try PairedPhones(path: base + "/state/menagerie/phones.json").add(phone)

  let environment = ProcessInfo.processInfo.environment.merging([
    "XDG_CONFIG_HOME": base + "/config", "XDG_STATE_HOME": base + "/state",
  ]) { $1 }
  let port = 19_184
  let serving = Process()
  serving.executableURL = URL(filePath: try #require(agent))
  serving.arguments = ["--listen", "127.0.0.1:\(port)"]
  serving.environment = environment
  try serving.run()
  defer {
    serving.terminate()
    serving.waitUntilExit()
  }
  let pairing = Pairing(
    mac: "mac", host: "127.0.0.1", agentPort: port, id: phone.id, key: phone.key)
  func choices() async throws -> [ChoicePlugin] {
    try await Pairing.choices(in: pairing.fetchPlugins())
  }
  for _ in 0..<100 where (try? await choices()) == nil {
    try await Task.sleep(for: .milliseconds(100))
  }
  #expect(try await choices().isEmpty)

  var store = LocalPlugins(agent: try #require(agent))
  store.environment = environment
  try await store.turnOn(try #require(try await store.list().first { $0.id == "nord-country" }))
  try await store.set("checkout", of: "nord-country", to: "/srv/nord-exit")
  try await store.set("machine", of: "nord-country", to: "box")
  let sent = try await choices()
  #expect(sent == [try #require(try await store.list().compactMap(\.choicePlugin).first)])
  #expect(try sent.first?.listScript().contains("/srv/nord-exit") == true)

  var stranger = pairing
  stranger.key = Sealed.newKey()
  await #expect(throws: (any Error).self) { try await stranger.fetchPlugins() }
  try await store.turnOff("nord-country")
  #expect(try await choices().isEmpty)
}
