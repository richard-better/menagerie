import Foundation
import Testing

@testable import Menagerie
@testable import MenagerieCore

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

/// A sync on this Mac: pushed, evaluated, checked against the caches, built,
/// then activated, from what its log said at each second.
func syncTrace() -> Trace {
  var log = JobLog()
  for (seconds, line) in [
    (0.0, "▸ Push checkout commits"), (2, "▸ Switch this Mac"),
    (3, "building the system configuration..."),
    (3, #"@nix {"action":"start","id":1,"level":4,"parent":0,"text":"evaluating x","type":0}"#),
    (13, #"@nix {"action":"stop","id":1}"#),
    (13, #"@nix {"action":"start","id":2,"level":4,"parent":0,"text":"q","type":109}"#),
    (20, #"@nix {"action":"stop","id":2}"#),
    (20, #"@nix {"action":"start","id":3,"level":0,"parent":0,"text":"","type":102}"#),
    (
      20,
      #"@nix {"action":"start","fields":["/nix/store/wzpflf42a1pv7rw0a1xs0hi5mnkdsfj7-a.drv"],"id":4,"level":3,"parent":0,"text":"building","type":105}"#
    ),
    (30, #"@nix {"action":"stop","id":4}"#), (30, #"@nix {"action":"stop","id":3}"#),
    (31, "setting up launchd services..."), (36, "Homebrew bundle..."),
  ] {
    log.append(line + "\n", at: at(seconds))
  }
  log.finish(at: at(40))
  return log.trace
}

@Test func theStoreKeepsTheNewestTracesOfEachMachineOnDisk() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: directory) }
  let store = TraceStore(directory: directory)
  var ids: [UUID] = []
  for index in 0...TraceStore.perMachine {
    let id = UUID()
    ids.append(id)
    store.add(
      TraceStore.Record(
        id: id, fleet: "f", machine: "mac", action: .sync, generation: UInt64(index),
        start: at(Double(index)), duration: 40),
      trace: syncTrace())
  }
  store.add(
    TraceStore.Record(
      id: UUID(), fleet: "f", machine: "server", action: .sync, start: at(0), duration: 1),
    trace: Trace())
  let reopened = TraceStore(directory: directory)
  #expect(reopened.records.count == TraceStore.perMachine + 1)
  #expect(!reopened.records.contains { $0.id == ids[0] } && reopened.trace(ids[0]) == nil)
  #expect(reopened.trace(ids[1]) == syncTrace())
  #expect(
    try FileManager.default.contentsOfDirectory(atPath: directory.path).count
      == TraceStore.perMachine + 2)
}

@MainActor @Test func aFinishedSyncKeepsItsTraceAndAGenerationShowsHowLongItsBuildTook()
  async throws
{
  let repo = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: repo) }
  _ = try Runner.git(repo.path, ["init", "-q", "-b", "main"])
  let traces = TraceStore()
  traces.add(
    TraceStore.Record(
      id: UUID(), fleet: Fleet.path, machine: "test", action: .sync, failure: "broke",
      generation: 7, start: at(0), duration: 5),
    trace: syncTrace())
  let built = UUID()
  traces.add(
    TraceStore.Record(
      id: built, fleet: Fleet.path, machine: "test", action: .sync, generation: 7, start: at(1),
      duration: 40),
    trace: syncTrace())
  let model = Model(
    notifications: DeploymentNotifications(requestAuthorization: { false }, post: { _ in }),
    traces: traces)
  #expect(model.buildTrace("test", generation: 7)?.id == built)
  #expect(model.buildTrace("test", generation: 8) == nil)
  model.fleet = try Fleet.parse(
    "version: 1\nmachines: {test: {agent: 'http://localhost:9184', sync: {preset: nix-darwin, repo: '\(repo.path)'}}}"
  )
  await model.deploy("test", action: .sync) { _, _, buffer in
    buffer.append("▸ Switch this Mac\n")
    buffer.append(line: "setting up launchd services...", at: Date())
  }?.value
  let job = try #require(model.jobs["test"])
  #expect(
    job.trace.end != nil
      && job.trace.spans.map(\.name) == ["Switch this Mac", "setting up launchd services"])
  let saved = try #require(model.traceRecords.last)
  #expect(saved.machine == "test" && saved.action == .sync && saved.failure == nil)
}
