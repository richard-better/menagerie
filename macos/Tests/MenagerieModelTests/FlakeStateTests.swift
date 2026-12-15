import Foundation
import MenagerieCore
import Synchronization
import Testing

@testable import Menagerie

@MainActor @Test func flakeChecksStayBoundedUntilEveryInputFinishes() async throws {
  let repo = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: repo) }
  let names = (0..<24).map { "input\($0)" }
  let inputs = Dictionary(uniqueKeysWithValues: names.map { ($0, "source") })
  let lock: [String: Any] = [
    "root": "root",
    "nodes": [
      "root": ["inputs": inputs],
      "source": [
        "locked": [
          "type": "github", "owner": "org", "repo": "project",
          "rev": String(repeating: "a", count: 40),
        ]
      ],
    ],
  ]
  try JSONSerialization.data(withJSONObject: lock).write(
    to: repo.appendingPathComponent("flake.lock"))
  let counts = Mutex((active: 0, peak: 0, finished: 0))
  let state = FlakeState()
  await state.load(repo.path, branch: "main", force: false) { input, _ in
    counts.withLock {
      $0.active += 1
      $0.peak = max($0.peak, $0.active)
    }
    defer {
      counts.withLock {
        $0.active -= 1
        $0.finished += 1
      }
    }
    try await Task.sleep(for: .milliseconds(input.id == "input0" ? 30 : 3))
    throw FleetError(input.id)
  }
  let result = counts.withLock { $0 }
  #expect(result.peak <= 4)
  #expect(result.finished == names.count)
  #expect(Set(state.failures.keys) == Set(names))
  #expect(!state.checking)
}

@MainActor @Test func reviewOnlyIncludesCheckedEligibleInputs() async throws {
  let repo = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: repo) }
  let revision = String(repeating: "a", count: 40)
  let next = String(repeating: "b", count: 40)
  let lock: [String: Any] = [
    "root": "root",
    "nodes": [
      "root": [
        "inputs": [
          "current": "source", "update": "source", "diverged": "source",
          "failed": "source", "shared": ["update"],
        ]
      ],
      "source": ["locked": ["type": "github", "owner": "org", "repo": "project", "rev": revision]],
    ],
  ]
  try JSONSerialization.data(withJSONObject: lock).write(
    to: repo.appendingPathComponent("flake.lock"))
  let state = FlakeState()
  @Sendable func check(_ input: FlakeLock.Input, _: Cancellation) async throws -> FlakeCheck {
    if input.id == "failed" { throw FleetError("Offline") }
    return FlakeCheck(
      head: input.id == "current" ? revision : next, ahead: 1, diverged: input.id == "diverged")
  }
  await state.load(repo.path, branch: "main", force: false, check: check)
  #expect(state.targets == ["update"])
  #expect(state.orderedInputs.map(\.id) == ["diverged", "update", "failed", "current", "shared"])
  state.selection = ["shared", "failed", "current"]
  #expect(state.targets == ["failed"])
  state.selection.removeAll()
  await state.load(repo.path, branch: "main", force: true, check: check)
  #expect(state.targets.isEmpty)
}
