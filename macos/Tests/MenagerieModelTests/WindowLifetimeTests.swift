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
  model.isCommitSheetPresented = true
  model.message = "draft"
  model.included = ["file"]
  model.terminals[TerminalID("test")] = TerminalSession(machine: machine, name: "test")
  model.detachedTerminals.insert(TerminalID("test"))
  model.terminals[TerminalID("first")] = TerminalSession(
    machine: fleet.machines["first"]!, name: "first")
  let job = Job()
  model.jobs["test"] = job
  model.closeWindow()
  #expect(model.selected == "test")
  #expect(!model.isCommitSheetPresented)
  // A terminal in its own window outlives the fleet window; one in the panel ends with it.
  #expect(model.terminals[TerminalID("test")] != nil)
  #expect(model.terminals[TerminalID("first")] == nil)
  model.closeTerminal(TerminalID("test"))
  #expect(model.terminals.isEmpty)
  #expect(model.message.isEmpty && model.included.isEmpty)
  #expect(model.jobs["test"] === job && !job.cancel.isCancelled)
}

@MainActor @Test func closingAnIdleWindowDoesNotInvalidateTheClosedScene() {
  let model = Model()
  let notifications = Mutex(0)
  withObservationTracking {
    _ = model.terminals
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
