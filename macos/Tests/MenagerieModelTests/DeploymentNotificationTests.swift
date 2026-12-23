import Foundation
import MenagerieCore
import Testing

@testable import Menagerie

@MainActor @Test(arguments: [false, true])
func deploymentCompletionNotifiesForSyncAndRollback(fails: Bool) async throws {
  let repo = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: repo) }
  _ = try Runner.git(repo.path, ["init", "-q", "-b", "main"])
  var requests = 0
  var delivered: [DeploymentNotifications.Completion] = []
  let notifications = DeploymentNotifications(
    requestAuthorization: {
      requests += 1
      return true
    }, post: { delivered.append($0) })
  let model = Model(notifications: notifications)
  model.fleet = try Fleet.parse(
    "version: 1\nmachines: {test: {agent: 'http://localhost:9184', sync: {preset: nix-darwin, repo: '\(repo.path)'}}}"
  )
  #expect(requests == 0 && delivered.isEmpty)
  for action in [Deployment.Action.sync, .rollback(to: 2)] {
    let pending = model.deploy(
      "test", action: action,
      run: { _, _, _ in
        if fails { throw FleetError("fixture rebuild failed") }
      })
    await pending?.value
    #expect(model.jobs["test"]?.running == false)
  }
  #expect(requests == 1)
  #expect(
    delivered.map(\.title) == [
      "test: Sync \(fails ? "failed" : "succeeded")",
      "test: Rollback \(fails ? "failed" : "succeeded")",
    ])
  #expect(
    delivered.allSatisfy {
      $0.body == (fails ? "fixture rebuild failed" : "Deployment completed successfully.")
    })
}

@MainActor @Test func notificationAuthorizationDenialIsRequestedOnlyOnce() async {
  var requests = 0
  let notifications = DeploymentNotifications(
    requestAuthorization: {
      requests += 1
      return false
    }, post: { _ in Issue.record("Denied notifications must not be posted") })
  #expect(requests == 0)
  await notifications.completed(machine: "test", action: .sync, failure: nil)
  await notifications.completed(machine: "test", action: .rollback(to: 2), failure: "failed")
  #expect(requests == 1)
}

@MainActor @Test func aSyncHeldByTailscaleOffersItsSignInLinkWhileItWaits() async throws {
  let repo = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: repo) }
  _ = try Runner.git(repo.path, ["init", "-q", "-b", "main"])
  let model = Model(
    notifications: DeploymentNotifications(requestAuthorization: { false }, post: { _ in }))
  model.fleet = try Fleet.parse(
    "version: 1\nmachines: {test: {agent: 'http://localhost:9184', sync: {preset: nix-darwin, repo: '\(repo.path)'}}}"
  )
  let signedIn = Cancellation()
  let task = model.deploy("test", action: .sync) { _, _, buffer in
    buffer.signIn = URL(string: "https://login.tailscale.com/a/abc123")
    while !signedIn.isCancelled { try await Task.sleep(for: .milliseconds(20)) }
    buffer.signIn = nil
  }
  while model.jobs["test"]?.signIn == nil { try await Task.sleep(for: .milliseconds(20)) }
  #expect(model.jobs["test"]?.signIn?.absoluteString == "https://login.tailscale.com/a/abc123")
  #expect(model.jobs["test"]?.running == true)
  signedIn.cancel()
  await task?.value
  #expect(model.jobs["test"]?.signIn == nil)
  #expect(model.jobs["test"]?.result == "Succeeded")
}

@MainActor @Test func aJobIsKeptWhileMacOSStillAsksAboutNotifications() async throws {
  let repo = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: repo) }
  _ = try Runner.git(repo.path, ["init", "-q", "-b", "main"])
  let (answer, answered) = AsyncStream<Void>.makeStream()
  var keptBeforeAsking = false
  var model: Model?
  let notifications = DeploymentNotifications(
    requestAuthorization: {
      keptBeforeAsking = model?.traceRecords.count == 1
      for await _ in answer {}
      return false
    }, post: { _ in })
  model = Model(notifications: notifications)
  model?.fleet = try Fleet.parse(
    "version: 1\nmachines: {test: {agent: 'http://127.0.0.1:1', sync: {preset: nix-darwin, repo: '\(repo.path)'}}}"
  )
  let pending = model?.deploy("test", action: .sync) { _, _, buffer in
    buffer.append("▸ Switch this Mac\n")
  }
  // Someone answers in the end, whether or not the job waited for it.
  Task {
    try? await Task.sleep(for: .seconds(2))
    answered.finish()
  }
  await pending?.value
  #expect(keptBeforeAsking)
}
