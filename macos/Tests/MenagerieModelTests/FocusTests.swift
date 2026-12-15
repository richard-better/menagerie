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

@MainActor private func explorerModel(_ defaults: UserDefaults) throws -> Model {
  let model = Model(path: "/test/fleet.yaml", explorerDefaults: defaults)
  model.fleet = try Fleet.parse(
    """
    version: 1
    repo: /test/checkout
    machines:
      first: {agent: 'http://localhost:9184', sync: {preset: nix-darwin, repo: /test/checkout}}
      second: {ssh: second, sync: {preset: nixos, repo: /test/checkout}}
      other: {}
    """)
  model.selected = "first"
  return model
}

@MainActor @Test func nixBackReturnsToTheOwningWorkflow() throws {
  let suite = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let model = try explorerModel(defaults)
  let routes: [(Model.Focus?, ExplorerTab)] = [
    (.history, .generations), (.history, .builds), (.inputs, .inputs), (nil, .preview),
    (nil, .store),
  ]
  for (origin, tab) in routes {
    model.focus = origin
    model.explore(tab)
    #expect(model.explorerTab == tab)
    model.explorerTab = .options
    model.explore(.store)
    #expect(model.explorerTab == .store)
    model.goBack()
    #expect(model.focus == origin)
  }
  model.focus = .disk
  model.explore(.store)
  #expect(model.focus == .explorer(returnTo: .disk))
  model.fleet?.machines["first"]?.agent = nil
  model.goBack()
  #expect(model.focus == nil)
}

@MainActor @Test func explorerRemembersAvailableTabsPerMachineAcrossLaunches() throws {
  let suite = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let model = try explorerModel(defaults)
  model.explore()
  #expect(model.explorerTabs == ExplorerTab.allCases)
  #expect(model.explorerTab == .generations)
  model.explorerTab = .options
  model.goBack()
  #expect(model.focus == nil)
  model.selected = "second"
  model.explore()
  #expect(model.explorerTab == .generations)
  model.explorerTab = .store
  model.selected = "other"
  #expect(model.focus == nil)
  model.explore(.inputs)
  #expect(model.explorerTabs == [.builds, .inputs])
  #expect(model.explorerTab == .inputs)
  let reopened = try explorerModel(defaults)
  reopened.explore()
  #expect(reopened.explorerTab == .options)
  reopened.fleet?.repo = nil
  #expect(reopened.explorerTabs == [.generations, .store, .builds])
  #expect(reopened.explorerTab == .generations)
  reopened.selected = "second"
  reopened.explore()
  #expect(reopened.explorerTab == .store)
}

@MainActor @Test func checkoutNoticeStaysWithThisMac() throws {
  let model = Model()
  model.fleet = try Fleet.parse(
    """
    version: 1
    repo: /test/checkout
    machines:
      local: {agent: 'http://localhost:9184'}
      forwarded: {agent: 'http://localhost:9185', ssh: server}
    """)
  model.selected = "local"
  model.checkout = Checkout(counts: Counts(ahead: 0, behind: 0), dirty: false)
  #expect(model.checkoutNotice == nil)
  model.checkout?.dirty = true
  #expect(model.checkoutNotice?.dirty == true)
  model.selected = "forwarded"
  #expect(model.checkoutNotice == nil)
  model.checkout = Checkout(counts: Counts(ahead: 1, behind: 0), dirty: false)
  #expect(model.checkoutNotice == nil)
  model.selected = "local"
  #expect(model.checkoutNotice?.counts.ahead == 1)
}
