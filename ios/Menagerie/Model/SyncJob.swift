import FleetKit
import Foundation
import Observation

/// A rebuild on one machine and the log it prints. It runs on the machine on
/// its own (`RemoteJob`); the app starts it over SSH and follows its log.
@MainActor @Observable final class SyncJob: Identifiable {
  enum State: Equatable {
    case running, succeeded, cancelled
    case failed(String)
  }
  let id = UUID()
  let machine: String
  let action: RebuildAction
  let started = Date()
  private(set) var lines: [String] = []
  /// The end of the log that has no newline yet.
  private var partial = ""
  var state = State.running
  /// Where to sign in while Tailscale holds the job's connection for a check.
  var signIn: URL?
  /// Whether Cancel was asked for and the machine is stopping the rebuild.
  var stopping = false
  /// The rebuild on the machine, once it is started.
  var remote: RemoteJob?
  var task: Task<Void, Never>?
  init(machine: String, action: RebuildAction) {
    self.machine = machine
    self.action = action
  }
  var running: Bool { state == .running }
  /// The job's title, as the Mac app labels the step.
  var title: String {
    switch action {
    case .sync: "Sync \(machine)"
    case .build: "Build \(machine)"
    case .rollback(let generation): "Roll back \(machine) to generation \(generation)"
    }
  }
  var result: String? {
    switch state {
    case .running: nil
    case .succeeded: "Succeeded"
    case .cancelled: "Cancelled"
    case .failed(let reason): reason
    }
  }
  /// The last line with something on it, for a one-line summary.
  var lastLine: String? {
    let tail = partial.trimmingCharacters(in: .whitespaces)
    return tail.isEmpty ? lines.last { !$0.trimmingCharacters(in: .whitespaces).isEmpty } : tail
  }
  /// Every line, the unfinished one included.
  var shown: [String] { partial.isEmpty ? lines : lines + [partial] }
  /// Adds output as it arrives, in pieces that need not end lines.
  func append(_ text: String) {
    var pieces = (partial + text).split(separator: "\n", omittingEmptySubsequences: false)
    partial = String(pieces.removeLast())
    lines += pieces.map { String($0.replacing("\r", with: "")) }
  }
  func finish(_ state: State) {
    if !partial.isEmpty {
      lines.append(partial)
      partial = ""
    }
    signIn = nil
    self.state = state
  }
}
