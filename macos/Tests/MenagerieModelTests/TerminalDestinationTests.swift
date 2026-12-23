import AppKit
import MenagerieCore
import Testing

@testable import Menagerie

@MainActor @Test func localTerminalUsesSelectedCheckoutAndHomeFallback() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }
  let fleet = try Fleet.parse(
    """
    version: 1
    repo: /controller
    machines:
      selected: {agent: 'http://localhost:9184', sync: {preset: custom, repo: '\(directory.path)', command: echo}}
      unmanaged: {agent: 'http://localhost:9184'}
    """)
  #expect(
    TerminalSession.command(machine: fleet.machines["selected"]!, name: "selected")?.directory
      == directory.path)
  #expect(
    TerminalSession.command(machine: fleet.machines["unmanaged"]!, name: "unmanaged")?.directory
      == NSHomeDirectory())
}

@MainActor @Test(arguments: ["retarget", "remove"])
func fleetReloadEndsSessionsWithChangedDestinations(change: String) async throws {
  let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: path) }
  let original = "version: 1\nmachines: {test: {ssh: 'old@invalid.invalid'}}"
  try original.write(to: path, atomically: true, encoding: .utf8)
  let model = Model(path: path.path)
  await model.reload()
  model.selected = "test"
  model.startTerminal(model.terminalID)
  let session = try #require(model.terminals[TerminalID("test")])
  defer { session.transport.stop() }
  await model.reload()
  #expect(model.terminals[TerminalID("test")] === session)
  let replacement =
    change == "retarget"
    ? original.replacingOccurrences(of: "old@", with: "new@")
    : "version: 1\nmachines: {}"
  try replacement.write(to: path, atomically: true, encoding: .utf8)
  await model.reload()
  #expect(model.terminals.isEmpty)
  #expect(!session.transport.input.enqueue(Data("must not reach old host".utf8)))
}

@MainActor @Test(arguments: ["machines: [", "version: 1\nmachines: { test: { shh: typo } }", nil])
func aFleetFileThatStopsParsingKeepsTheLastFleetAndItsShells(broken: String?) async throws {
  let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: path) }
  // A local machine's shell waits for input, so only the reload could end it. An SSH
  // session to a host that does not resolve would end by itself, racing the checks.
  let working = "version: 1\nmachines: {test: {agent: 'http://127.0.0.1:9184'}}"
  try working.write(to: path, atomically: true, encoding: .utf8)
  let model = Model(path: path.path)
  await model.reload()
  await model.poll(using: { _, _ in
    var result = PollResult()
    result.observations["test"] = LiveReport(error: "retained")
    return result
  })
  let session = try #require(model.startTerminal(TerminalID("test")))
  defer { session.transport.stop() }
  let generation = model.generation
  if let broken {
    try broken.write(to: path, atomically: true, encoding: .utf8)
  } else {
    try FileManager.default.removeItem(at: path)
  }
  await model.reload()
  #expect(model.fleetProblem == (broken == nil ? .missing : model.fleetProblem))
  #expect(model.fleetProblemNote?.hasPrefix("Still showing the last fleet that worked.") == true)
  #expect(model.fleet?.order == ["test"] && model.generation == generation)
  #expect(model.terminals[TerminalID("test")] === session && !session.transport.finished)
  #expect(model.observations["test"]?.error == "retained")
  try working.write(to: path, atomically: true, encoding: .utf8)
  await model.reload()
  #expect(model.fleetProblem == nil && model.fleetProblemNote == nil)
}

@MainActor @Test func aFirstFleetFileListsThisMacAndReadableErrors() async throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: directory) }
  let path = directory.appendingPathComponent("menagerie/fleet.yaml").path
  let model = Model(path: path, hostname: "my-mac")
  await model.reload()
  // With no file the fleet is this Mac, and nothing is written or complained of.
  #expect(model.fleetProblem == .missing && model.fleetProblemNote == nil)
  #expect(model.isOnlyThisMac && model.singleMachine && model.selected == "my-mac")
  #expect(!model.canPair && !FileManager.default.fileExists(atPath: path))
  var opened: URL?
  model.editFleet(hostname: "my-mac") { opened = $0 }
  #expect(opened?.path == path)
  let fleet = try Fleet.load(path: path)
  #expect(fleet.order == ["my-mac"] && fleet.repo == nil)
  #expect(Deployment.isLocal("my-mac", fleet.machines["my-mac"]!, hostname: "other"))
  #expect(try Fleet.parse(Fleet.starter(hostname: "9 o'clock")).order == ["9 o'clock"])
  // An existing file is opened as it is.
  try "version: 1\nmachines: { a: { device: toaster } }".write(
    toFile: path, atomically: true, encoding: .utf8)
  model.editFleet(hostname: "my-mac") { _ in }
  await model.reload()
  guard case .invalid(let reason) = model.fleetProblem else {
    Issue.record("expected an invalid fleet")
    return
  }
  #expect(model.fleetProblemNote?.hasPrefix("The fleet file can’t be read") == true)
  try "version: 1\nmachines: { a: {}, b: {} }".write(
    toFile: path, atomically: true, encoding: .utf8)
  await model.reload()
  #expect(!model.isOnlyThisMac && model.fleet?.order == ["a", "b"] && model.selected == "a")
  #expect(reason.contains("machines.a.device") && !reason.contains("DecodingError"))
}

@MainActor @Test(arguments: [false, true])
func localTerminalFallsBackWhenCheckoutIsNotADirectory(isFile: Bool) throws {
  let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: path) }
  if isFile { try Data().write(to: path) }
  let fleet = try Fleet.parse(
    "version: 1\nmachines: {test: {agent: 'http://localhost:9184', sync: {preset: custom, repo: '\(path.path)', command: echo}}}"
  )
  #expect(
    TerminalSession.command(machine: fleet.machines["test"]!, name: "test")?.directory
      == NSHomeDirectory())
}

@MainActor @Test func terminalRequiresALocalOrSSHDestination() throws {
  let model = Model()
  model.fleet = try Fleet.parse(
    "version: 1\nmachines: {none: {}, remote: {ssh: 'test@invalid.invalid'}, local: {agent: 'http://localhost:9184'}}"
  )
  model.selected = "remote"
  #expect(model.canOpenTerminal)
  model.selected = "local"
  #expect(model.canOpenTerminal)
  model.selected = "none"
  #expect(!model.canOpenTerminal)
  model.startTerminal(model.terminalID)
  #expect(model.terminals.isEmpty)
}

@MainActor @Test func alternateLoginsKeepTheFleetDestinationAndDistinctSessions() throws {
  let fleet = try Fleet.parse(
    """
    version: 1
    machines:
      remote: {ssh: me@alias, ssh_users: [me, deploy, media, deploy]}
    """)
  let model = Model()
  model.fleet = fleet
  model.selected = "remote"
  let machine = try #require(fleet.machines["remote"])
  #expect(model.additionalLogins == ["deploy", "media"])
  #expect(
    TerminalSession.command(machine: machine, name: "remote", user: "media")?.arguments == [
      "-tt", "-l", "media", "--", "me@alias",
    ])
  #expect(
    TerminalSession.command(machine: machine, name: "remote")?.arguments == [
      "-tt", "--", "me@alias",
    ])
  #expect(TerminalSession.command(machine: machine, name: "remote", user: "-o") == nil)
  #expect(TerminalID("remote", user: "deploy") != TerminalID("remote"))
  #expect(TerminalID("remote", user: "deploy").title(in: fleet) == "deploy@remote")
  #expect(throws: (any Error).self) {
    try Fleet.parse("version: 1\nmachines: {host: {ssh: alias, ssh_users: ['bad user']}}")
  }
}
