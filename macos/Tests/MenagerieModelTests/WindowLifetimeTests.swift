import AppKit
import MenagerieCore
import Observation
import Synchronization
import Testing

@testable import Menagerie

@MainActor @Test func shellModelDoesNotRetainItsTerminalView() throws {
  let machine = try Fleet.parse("version: 1\nmachines: {test: {}}").machines["test"]!
  let session = TerminalSession(machine: machine, name: "test")
  weak var oldView: TerminalGridView?
  autoreleasepool {
    let view = session.view
    oldView = view
    #expect(session.view === view)
    #expect(view.transport === session.transport)
  }
  #expect(oldView == nil)
  #expect(session.view.transport === session.transport)
}

@MainActor @Test func closingWindowDropsPanelsAndDraftButKeepsSelectionJobsAndTerminals() throws {
  let model = Model()
  let fleet = try Fleet.parse("version: 1\nmachines: {first: {}, test: {}}")
  model.fleet = fleet
  let machine = fleet.machines["test"]!
  model.selected = "test"
  model.inspector = .log
  model.isCommitSheetPresented = true
  model.message = "draft"
  model.included = ["file"]
  model.terminals["test"] = TerminalSession(machine: machine, name: "test")
  let job = Job()
  model.jobs["test"] = job
  model.closeWindow()
  #expect(model.selected == "test")
  #expect(model.inspector == nil && !model.isCommitSheetPresented)
  // Terminals have their own windows and outlive the fleet window.
  #expect(model.terminals["test"] != nil)
  model.closeTerminal("test")
  #expect(model.terminals.isEmpty)
  #expect(model.message.isEmpty && model.included.isEmpty)
  #expect(model.jobs["test"] === job && !job.cancel.isCancelled)
}

@MainActor @Test func closingAnIdleWindowDoesNotInvalidateTheClosedScene() {
  let model = Model()
  let notifications = Mutex(0)
  withObservationTracking {
    _ = model.terminals
    _ = model.inspector
    _ = model.isCommitSheetPresented
    _ = model.files
    _ = model.included
    _ = model.message
    _ = model.commitNote
  } onChange: {
    notifications.withLock { $0 += 1 }
  }
  model.closeWindow()
  #expect(notifications.withLock { $0 } == 0)
}
