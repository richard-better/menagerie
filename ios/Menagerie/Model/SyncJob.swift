import Foundation
import Observation

/// A rebuild on one machine and the log it prints. On the Mac this is a
/// `RemoteJob` started over SSH; in the demo the log is scripted.
@MainActor @Observable final class SyncJob: Identifiable {
  enum Action: Equatable, Sendable {
    case sync
    /// Builds a commit on the branch as a new generation.
    case build(rev: String)
    case rollBack(generation: UInt64)
  }
  enum State: Equatable {
    case running, succeeded, cancelled
  }
  let id = UUID()
  let machine: String
  let action: Action
  let started = Date()
  var lines: [String] = []
  var state = State.running
  var task: Task<Void, Never>?
  init(machine: String, action: Action) {
    self.machine = machine
    self.action = action
  }
  var running: Bool { state == .running }
  /// The job's title, as the Mac app labels the step.
  var title: String {
    switch action {
    case .sync: "Sync \(machine)"
    case .build: "Build \(machine)"
    case .rollBack(let generation): "Roll back \(machine) to generation \(generation)"
    }
  }
  var result: String? {
    switch state {
    case .running: nil
    case .succeeded: "Succeeded"
    case .cancelled: "Cancelled"
    }
  }
}
