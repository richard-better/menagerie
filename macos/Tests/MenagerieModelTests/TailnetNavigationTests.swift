import Testing

@testable import Menagerie
@testable import MenagerieCore

@MainActor @Test func tailnetNavigationPreservesFleetSelection() throws {
  let model = Model()
  model.fleetProblem = .missing
  #expect(model.showsTailnet == (Tailnet.executable != nil))
  model.fleetProblem = .invalid("bad file")
  #expect(!model.showsTailnet)
  model.fleet = try Fleet.parse("version: 1\nmachines:\n  studio: {}")
  model.selected = "studio"
  model.focus = .tailnet
  #expect(model.showsTailnet)
  model.focus = .peerShell(TerminalID("other"), "studio")
  #expect(model.isShell)
  model.goBack()
  #expect(model.showsTailnet)
  model.goBack()
  #expect(model.focus == nil)
  #expect(model.selected == "studio")
}
