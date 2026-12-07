import Foundation
import Testing

@testable import MenagerieCore

/// The script runs in a local shell against a clone, as it would in a
/// machine's checkout at the far end of SSH.
@Test func remoteHistoryFetchesCountsAndLogsFromAMachinesCheckout() throws {
  let origin = try Repository()
  defer { origin.remove() }
  let rev = { (repo: String) in
    try Runner.git(repo, ["rev-parse", "HEAD"]).trimmingCharacters(in: .newlines)
  }
  let old = try rev(origin.path)
  let clone = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
  defer { try? FileManager.default.removeItem(atPath: clone) }
  _ = try Runner.run(Command("/usr/bin/git", ["clone", "-q", origin.path, clone])).checked()
  // Origin moves on after the clone: the script's fetch has to find these.
  for message in ["feat: second", "fix: third"] {
    _ = try Runner.git(origin.path, ["commit", "-q", "--allow-empty", "-m", message])
  }
  let tip = try rev(origin.path)
  let unknown = String(repeating: "e", count: 40)
  let script = RemoteHistory.script(
    repo: clone, branch: "main", revisions: [old, tip, unknown, "main; rm -rf ~"])
  #expect(!script.contains("\\") && !script.contains("rm -rf"))
  let output = try Runner.run(Command("/bin/sh", ["-c", script])).checked()
  let result = try RemoteHistory.parse(output, branch: "main")
  #expect(result.history.upstream == tip)
  #expect(result.history.commits.map(\.subject) == ["fix: third", "feat: second", "initial"])
  #expect(result.drift == [old: Counts(ahead: 0, behind: 2), tip: Counts(ahead: 0, behind: 0)])
}

@Test func remoteHistoryRefusesOutputWithoutUpstream() {
  #expect(throws: FleetError.self) { try RemoteHistory.parse("log\n", branch: "main") }
  #expect(throws: FleetError.self) { try RemoteHistory.parse("upstream x\nlog\n", branch: "main") }
}
