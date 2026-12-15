import Foundation
import Testing

@testable import Menagerie
@testable import MenagerieCore

private actor ReviewGate {
  private var released = false
  private var continuation: CheckedContinuation<Void, Never>?
  func wait() async { if !released { await withCheckedContinuation { continuation = $0 } } }
  func release() {
    released = true
    continuation?.resume()
    continuation = nil
  }
}
private func reviewFleet(_ repo: String, branch: String = "main", command: String = "echo draft")
  throws -> Fleet
{
  try Fleet.parse(
    "version: 1\nrepo: \(repo)\nbranch: \(branch)\ncommit_message: \(command)\nmachines: {}")
}
@MainActor @Test func commitLoadsClearSelectionAndDiscardStaleResults() async throws {
  let model = Model()
  model.fleet = try reviewFleet("/old")
  model.files = [Change(path: "previous", kind: "new")]
  model.included = ["previous"]
  let gate = ReviewGate()
  let (entered, signal) = AsyncStream<Void>.makeStream()
  let oldTask = model.loadChanges(using: { _ in
    signal.yield()
    await gate.wait()
    return [Change(path: "old", kind: "new")]
  })
  let old = try #require(oldTask)
  #expect(model.files.isEmpty && model.included.isEmpty)
  for await _ in entered.prefix(1) {}
  model.fleet = try reviewFleet("/new", branch: "next", command: "echo new")
  let newTask = model.loadChanges(using: { _ in [Change(path: "new", kind: "new")] })
  let new = try #require(newTask)
  await new.value
  await gate.release()
  await old.value
  #expect(model.files.map(\.path) == ["new"] && model.included == ["new"])
  #expect(model.commitContext?.repo == "/new" && model.commitContext?.branch == "next")
}
@MainActor @Test func draftsCannotOverwriteAChangedCommitContextOrSelection() async throws {
  let model = Model()
  model.fleet = try reviewFleet("/old")
  await model.loadChanges(using: { _ in [Change(path: "file", kind: "new")] })?.value
  let gate = ReviewGate()
  let (entered, signal) = AsyncStream<Void>.makeStream()
  let draftTask = model.draft(using: { command, repo, _ in
    #expect(repo == "/old" && command == "echo draft")
    signal.yield()
    await gate.wait()
    return ("stale message", [])
  })
  let draft = try #require(draftTask)
  for await _ in entered.prefix(1) {}
  model.fleet = try reviewFleet("/new", command: "echo new")
  await model.loadChanges(using: { _ in [Change(path: "new", kind: "new")] })?.value
  let message = model.message
  await gate.release()
  await draft.value
  #expect(model.message == message && !model.drafting)
}
@MainActor @Test func popoverJobsSelectTheirMachineAndShareCheckoutExclusion() async throws {
  let directory = try modelReviewRepository()
  defer { try? FileManager.default.removeItem(at: directory) }
  let model = Model(
    notifications: DeploymentNotifications(requestAuthorization: { false }, post: { _ in }))
  model.fleet = try Fleet.parse(
    """
    version: 1
    repo: /test-checkout
    machines:
      first: {agent: 'http://localhost:9184', sync: {preset: custom, repo: /test-checkout, command: echo}}
      clicked: {agent: 'http://localhost:9184', sync: {preset: custom, repo: /test-checkout, command: echo}}
    """)
  model.selected = "first"
  let gate = ReviewGate()
  model.deploy("clicked", action: .sync, run: { _, _, _ in await gate.wait() })
  #expect(
    model.selected == "clicked" && model.jobs["clicked"]?.running == true
  )
  model.deploy("first", action: .sync, run: { _, _, _ in Issue.record("Concurrent checkout job") })
  #expect(model.jobs["first"] == nil)
  model.jobs["clicked"]?.cancel.cancel()
  #expect(model.jobs["clicked"]?.cancel.isCancelled == true)
  await gate.release()
}
@MainActor @Test(arguments: ["repo", "branch", "command"])
func commitRefusesChangedCheckoutSettings(setting: String) async throws {
  let model = Model()
  model.fleet = try reviewFleet("/old")
  await model.loadChanges(using: { _ in [Change(path: "selected", kind: "new")] })?.value
  model.fleet = try reviewFleet(
    setting == "repo" ? "/new" : "/old", branch: setting == "branch" ? "next" : "main",
    command: setting == "command" ? "echo next" : "echo draft")
  model.commit()
  #expect(!model.committing)
}
@MainActor @Test func draftIsDiscardedWhenSelectionChanges() async throws {
  let model = Model()
  model.fleet = try reviewFleet("/old")
  await model.loadChanges(using: { _ in [Change(path: "selected", kind: "new")] })?.value
  let before = model.message
  let gate = ReviewGate()
  let (entered, signal) = AsyncStream<Void>.makeStream()
  let pending = model.draft(using: { _, _, _ in
    signal.yield()
    await gate.wait()
    return ("stale", [])
  })
  let task = try #require(pending)
  for await _ in entered.prefix(1) {}
  model.included = []
  await gate.release()
  await task.value
  #expect(model.message == before)
}

@MainActor @Test func blockedGitDoesNotBlockSubsequentNetworkPolls() async throws {
  let model = Model()
  model.fleet = try reviewFleet("/unused")
  let gate = ReviewGate()
  let (entered, signal) = AsyncStream<Void>.makeStream()
  let pending = model.refreshComparison(using: { _, _, _ in
    signal.yield()
    await gate.wait()
    return PollResult()
  })
  let comparison = try #require(pending)
  for await _ in entered.prefix(1) {}
  let duplicate = model.refreshComparison(using: { _, _, _ in
    Issue.record("Overlapping Git comparison")
    return PollResult()
  })
  #expect(duplicate == nil)
  await model.poll(using: { _, _ in
    var result = PollResult()
    result.health["machine/0"] = "first"
    return result
  })
  await model.poll(using: { _, _ in
    var result = PollResult()
    result.health["machine/0"] = "second"
    return result
  })
  #expect(model.health["machine/0"] == "second")
  await gate.release()
  await comparison.value
}

private func modelReviewRepository() throws -> URL {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  _ = try Runner.git(directory.path, ["init", "-q", "-b", "main"])
  return directory
}
@MainActor @Test func jobsShareGitDirectoryIdentityAcrossRootAndSubdirectory() async throws {
  let directory = try modelReviewRepository()
  defer { try? FileManager.default.removeItem(at: directory) }
  let subdirectory = directory.appendingPathComponent("nested")
  try FileManager.default.createDirectory(at: subdirectory, withIntermediateDirectories: true)
  func fleet(_ path: String, name: String) throws -> Fleet {
    try Fleet.parse(
      "version: 1\nrepo: '\(path)'\nmachines: {\(name): {agent: 'http://127.0.0.1:1', sync: {preset: custom, repo: '\(path)', command: echo}}}"
    )
  }
  let model = Model(
    notifications: DeploymentNotifications(requestAuthorization: { false }, post: { _ in }))
  let gate = ReviewGate()
  model.fleet = try fleet(directory.path, name: "root")
  let (entered, signal) = AsyncStream<Void>.makeStream()
  let first = model.deploy(
    "root", action: .sync,
    run: { _, _, _ in
      signal.yield()
      await gate.wait()
    })
  for await _ in entered.prefix(1) {}
  model.fleet = try fleet(subdirectory.path, name: "nested")
  let second = model.deploy(
    "nested", action: .sync, run: { _, _, _ in Issue.record("Same Git directory ran concurrently") }
  )
  await second?.value
  #expect(model.jobs["nested"]?.result?.contains("already mutating") == true)
  await gate.release()
  await first?.value
}

@MainActor @Test func rollbackWaitsForConfirmation() async throws {
  let model = Model()
  model.fleet = try Fleet.parse(
    "version: 1\nmachines: {box: {sync: {preset: nixos, repo: /tmp}}, bare: {}}")
  model.request(.rollback(to: 3), on: "bare")
  #expect(model.deployRequest == nil)
  model.request(.rollback(to: 3), on: "box")
  #expect(model.isConfirmingDeploy && model.jobs["box"] == nil)
  #expect(model.deployRequest?.action == .rollback(to: 3))
  model.isConfirmingDeploy = false
  #expect(model.deployRequest == nil && model.jobs["box"] == nil)
}

@MainActor @Test func machineNavigationWrapsThroughTheFleetOrder() throws {
  let model = Model()
  model.fleet = try Fleet.parse("version: 1\nmachines: {a: {}, b: {}, c: {}}")
  model.selected = "a"
  model.select(offset: -1)
  #expect(model.selected == "c")
  model.select(offset: 1)
  model.select(offset: 1)
  #expect(model.selected == "b")
}

@MainActor @Test func onlyFinishedJobsCanBeDismissed() {
  let model = Model()
  let job = Job()
  model.jobs["box"] = job
  model.dismissJob("box")
  #expect(model.jobs["box"] === job)
  job.running = false
  model.dismissJob("box")
  #expect(model.jobs["box"] == nil)
}
@MainActor @Test func aPushedCommitClosesTheSheet() async throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  let origin = root.appendingPathComponent("origin.git").path
  let repo = root.appendingPathComponent("checkout").path
  try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
  _ = try Runner.git(root.path, ["init", "-q", "--bare", "-b", "main", origin])
  for args in [
    ["init", "-q", "-b", "main"], ["config", "user.name", "Test"],
    ["config", "user.email", "test@example.com"], ["config", "commit.gpgsign", "false"],
    ["commit", "-q", "--allow-empty", "-m", "initial"], ["remote", "add", "origin", origin],
    ["push", "-q", "origin", "main"],
  ] { _ = try Runner.git(repo, args) }
  try Data("changed".utf8).write(to: URL(fileURLWithPath: repo + "/file.txt"))
  let model = Model()
  model.fleet = try reviewFleet(repo)
  await model.loadChanges(using: { try Commit.changes(repo: $0) })?.value
  #expect(model.isCommitSheetPresented && model.included == ["file.txt"])
  model.message = "feat: add file"
  await model.commit()?.value
  #expect(!model.isCommitSheetPresented)
  #expect(try Runner.git(origin, ["log", "-1", "--format=%s", "main"]).contains("feat: add file"))
}

@MainActor @Test func remoteSyncsCanOverlapAfterPushingTheSameCheckout() async throws {
  let directory = try modelReviewRepository()
  defer { try? FileManager.default.removeItem(at: directory) }
  let model = Model(
    notifications: DeploymentNotifications(requestAuthorization: { false }, post: { _ in }))
  model.fleet = try Fleet.parse(
    """
    version: 1
    repo: '\(directory.path)'
    machines:
      one: {ssh: one, sync: {preset: custom, repo: /config, command: echo}}
      two: {ssh: two, sync: {preset: custom, repo: /config, command: echo}}
    """)
  let gate = ReviewGate()
  let (entered, signal) = AsyncStream<Void>.makeStream()
  let first = model.deploy("one", action: .sync) { _, _, _ in
    signal.yield()
    await gate.wait()
  }
  for await _ in entered.prefix(1) {}
  await model.deploy("two", action: .sync) { _, _, _ in }?.value
  #expect(model.jobs["two"]?.result == "Succeeded")
  #expect(model.jobs["one"]?.running == true)
  await gate.release()
  await first?.value
}
