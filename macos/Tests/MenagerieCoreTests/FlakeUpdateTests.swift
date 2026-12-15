import Foundation
import Testing

@testable import MenagerieCore

@Test func flakeInputsFollowRootEdgesAndKeepPins() throws {
  let sha = String(repeating: "a", count: 40)
  let next = String(repeating: "b", count: 40)
  let lock = try FlakeLock(
    """
    {"root":"config","nodes":{
      "config":{"inputs":{"one":"one_2","pin":"brew","shared":["one"],"tap":"tap"}},
      "one":{"locked":{"type":"path"}},
      "one_2":{"locked":{"type":"github","owner":"org","repo":"src","rev":"\(sha)"},"original":{"ref":"release-26.05"}},
      "brew":{"locked":{"type":"github","owner":"Homebrew","repo":"brew"},"original":{"ref":"7.0.18"}},
      "tap":{"locked":{"type":"git","url":"https://github.com/org/homebrew-tap.git"}}
    }}
    """)
  #expect(lock.inputs.map(\.id) == ["one", "pin", "shared", "tap"])
  #expect(lock.inputs.filter(\.canUpdate).map(\.id) == ["one", "tap"])
  #expect(
    lock.inputs[0].compare(to: next)?.absoluteString
      == "https://github.com/org/src/compare/\(sha)...\(next)")
  #expect(lock.inputs[0].compare(to: "bad") == nil)
  #expect(lock.inputs[1].version == "7.0.18")
  #expect(lock.inputs[3].repository == "org/homebrew-tap")
}

@Test func flakeUpdateReviewsAndPushesOnlyTheLock() throws {
  guard let nix = flakeTool("nix") else { return }
  let repo = try Repository()
  let dependency = try Repository()
  let origin = try Repository()
  defer {
    repo.remove()
    dependency.remove()
    origin.remove()
  }
  func advance(_ text: String) throws {
    try dependency.write("version", text)
    _ = try Runner.git(dependency.path, ["add", "version"])
    _ = try Runner.git(dependency.path, ["commit", "-qm", text])
  }
  try advance("first")
  try repo.write(
    "flake.nix",
    """
    { inputs.lib = { url = "git+file://\(dependency.path)?ref=main"; flake = false; }; outputs = inputs: {}; }
    """)
  _ = try Runner.git(repo.path, ["add", "flake.nix"])
  _ = try Runner.run(Command(nix, ["flake", "lock"], directory: repo.path)).checked()
  _ = try Runner.git(repo.path, ["add", "flake.lock"])
  _ = try Runner.git(repo.path, ["commit", "-qm", "lock"])
  _ = try Runner.git(origin.path, ["checkout", "-qb", "other"])
  _ = try Runner.git(repo.path, ["remote", "add", "origin", origin.path])
  _ = try Runner.git(repo.path, ["push", "--force", "origin", "main"])
  let lock = try FlakeLock.read(repo.path)
  try advance("second")
  try repo.write("other", "keep staged")
  _ = try Runner.git(repo.path, ["add", "other"])
  let update = try FlakeUpdate.prepare(
    repo: repo.path, branch: "main", lock: lock, names: ["lib"], cancel: Cancellation())
  #expect(update.changes == ["lib"])
  #expect(update.patch.contains("rev"))
  #expect(try FlakeLock.read(repo.path).text == lock.text)
  try repo.write("flake.lock", "local edits")
  #expect(throws: FleetError.self) { try update.apply() }
  #expect(Commit.smallText(repo: repo.path, path: "flake.lock") == "local edits")
  try repo.write("flake.lock", lock.text)
  try update.apply(message: "chore: update lib")
  #expect(try Runner.git(repo.path, ["diff", "--cached", "--name-only"]) == "other\n")
  #expect(
    try Runner.git(origin.path, ["show", "main:flake.lock"]) == FlakeLock.read(repo.path).text)
  #expect(try Runner.git(origin.path, ["diff", "--name-only", "main^", "main"]) == "flake.lock\n")
}
