import Foundation
import MenagerieCore
import Synchronization
import Testing

@testable import Menagerie

private actor Gate {
  private var continuation: CheckedContinuation<Void, Never>?
  private var released = false
  func wait() async { if !released { await withCheckedContinuation { continuation = $0 } } }
  func release() {
    released = true
    continuation?.resume()
  }
}
private func record(_ machine: String, ssh: String, fleet: String) -> JobStore.Record {
  JobStore.Record(fleet: fleet, machine: machine, action: .sync, job: RemoteJob(ssh: ssh))
}

@MainActor @Test func aRebuildLeftRunningIsFollowedAgainAfterARestart() async throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }
  let path = directory.appendingPathComponent("fleet.yaml").path
  try """
  version: 1
  machines:
    server: { ssh: me@server, sync: { preset: nixos } }
    moved: { ssh: me@new-address, sync: { preset: nixos } }
  """.write(toFile: path, atomically: true, encoding: .utf8)
  let jobs = directory.appendingPathComponent("state/jobs.json")
  // What the app wrote before it quit, with one fleet's records beside another's.
  let saved = record("server", ssh: "me@server", fleet: path)
  let before = JobStore(url: jobs)
  before.add(saved)
  before.add(record("moved", ssh: "me@old-address", fleet: path))
  before.add(record("server", ssh: "me@server", fleet: "/another/fleet.yaml"))

  let store = JobStore(url: jobs)
  let notified = Mutex<[String]>([])
  let model = Model(
    path: path,
    notifications: DeploymentNotifications(
      requestAuthorization: { true },
      post: { completion in notified.withLock { $0.append(completion.title) } }),
    store: store)
  let gate = Gate()
  let followed = Mutex<[RemoteJob]>([])
  model.following = { job, _, buffer, observer in
    followed.withLock { $0.append(job) }
    buffer.append("building\n")
    await gate.wait()
    observer.ended(job)
  }
  await model.reload()
  model.resumeJobs()
  // The rebuild shows as running again, with nothing started anew.
  let job = try #require(model.jobs["server"])
  #expect(job.running && job.remote == saved.job && model.jobs["moved"] == nil)
  #expect(store.records(fleet: path) == [saved])
  // Sync while it runs starts nothing either.
  let again = model.deploy(
    "server", action: .sync, run: { _, _, _ in Issue.record("started anew") })
  #expect(again == nil)
  await gate.release()
  while job.running { try await Task.sleep(for: .milliseconds(10)) }
  #expect(job.result == "Succeeded" && job.text.contains("Following the sync already running"))
  #expect(job.text.hasSuffix("building\n") && followed.withLock { $0 } == [saved.job])
  #expect(JobStore(url: jobs).records(fleet: path).isEmpty)
  #expect(JobStore(url: jobs).records(fleet: "/another/fleet.yaml").count == 1)
  while notified.withLock({ $0.isEmpty }) { try await Task.sleep(for: .milliseconds(10)) }
  #expect(notified.withLock { $0 } == ["server: Sync succeeded"])
}

@MainActor @Test func syncFollowsARebuildItLostSightOfAndLeavingSaysNothing() async throws {
  let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
  defer { try? FileManager.default.removeItem(atPath: path) }
  try "version: 1\nmachines: { server: { ssh: me@server, sync: { preset: nixos } } }".write(
    toFile: path, atomically: true, encoding: .utf8)
  let store = JobStore()
  let saved = record("server", ssh: "me@server", fleet: path)
  store.add(saved)
  let notified = Mutex(0)
  let model = Model(
    path: path,
    notifications: DeploymentNotifications(
      requestAuthorization: { true }, post: { _ in notified.withLock { $0 += 1 } }),
    store: store)
  model.following = { _, cancel, _, _ in
    while !cancel.isLeaving { try await Task.sleep(for: .milliseconds(5)) }
    throw FleetError("Left running on the machine")
  }
  await model.reload()
  // The record outlived a lost connection; Sync picks the rebuild up again.
  let started = model.deploy(
    "server", action: .sync, run: { _, _, _ in Issue.record("started anew") })
  let task = try #require(started)
  let job = try #require(model.jobs["server"])
  #expect(job.remote == saved.job && model.selected == "server")
  // Quitting leaves it running: its record stays and nothing is announced.
  job.cancel.leave()
  await task.value
  #expect(!job.running && store.records(fleet: path) == [saved])
  #expect(notified.withLock { $0 } == 0)
}
