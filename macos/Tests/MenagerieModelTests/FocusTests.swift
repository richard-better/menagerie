import Foundation
import MenagerieCore
import Testing

@testable import Menagerie

@MainActor @Test func choosingAnotherMachineLeavesTheFocusedView() throws {
  let model = Model()
  model.fleet = try Fleet.parse("version: 1\nmachines: {first: {}, second: {}}")
  model.selected = "first"
  model.focus = .history
  model.selected = "first"
  #expect(model.focus == .history)
  model.selected = "second"
  #expect(model.focus == nil)
}

@MainActor @Test func aSyncOfTheSelectedMachineKeepsItsLogInFocus() async throws {
  let repo = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: repo) }
  _ = try Runner.git(repo.path, ["init", "-q", "-b", "main"])
  let model = Model(
    notifications: DeploymentNotifications(requestAuthorization: { false }, post: { _ in }))
  model.fleet = try Fleet.parse(
    "version: 1\nmachines: {test: {agent: 'http://localhost:9184', sync: {preset: nix-darwin, repo: '\(repo.path)'}}}"
  )
  model.selected = "test"
  model.focus = .sync
  // Deploying selects the machine it runs on; that must not drop the log.
  let task = model.deploy("test", action: .rollback(to: 2), run: { _, _, _ in })
  #expect(task != nil)
  #expect(model.focus == .sync)
  #expect(model.jobs["test"]?.action == .rollback(to: 2))
  await task?.value
}

@MainActor @Test func nixBackReturnsToTheOwningWorkflow() {
  let model = Model()
  for focus in [Model.Focus.generations, .builds] {
    model.focus = focus
    model.goBack()
    #expect(model.focus == .history)
  }
  model.focus = .inputGraph
  model.goBack()
  #expect(model.focus == .inputs)
  for focus in [Model.Focus.options, .plan, .store(fromDisk: false)] {
    model.focus = focus
    model.goBack()
    #expect(model.focus == nil)
  }
}
