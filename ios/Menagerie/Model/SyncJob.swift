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
  /// When it ended, however it went.
  private(set) var ended: Date?
  private var log = JobLog()
  /// The log's lines, the unfinished one included.
  private(set) var shown: [Substring] = []
  /// Where its time has gone so far.
  var trace: Trace { log.trace }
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
    shown.last { !$0.allSatisfy(\.isWhitespace) }?.trimmingCharacters(in: .whitespaces)
  }
  /// Adds output as it arrives, in pieces that need not end lines.
  func append(_ text: String) { append([.text(text)]) }
  /// Adds output with the times its machine gave its lines.
  func append(_ pieces: [StampedLines.Piece]) {
    for piece in pieces {
      switch piece {
      case .text(let text): log.append(text)
      case .line(let line, let time): log.append(line: line, at: time)
      }
    }
    show()
  }
  func finish(_ state: State) {
    log.finish()
    show()
    signIn = nil
    ended = .now
    self.state = state
  }
  private func show() {
    shown = log.text.text.split(separator: "\n", omittingEmptySubsequences: false)
    if shown.last?.isEmpty == true { shown.removeLast() }
  }
}
