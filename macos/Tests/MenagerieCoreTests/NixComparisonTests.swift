import Foundation
import Testing

@testable import MenagerieCore

@Test func nixGenerationSelection() throws {
  let list = try NixProfile.Generations("5\n2\n10\n5\n3\n")
  #expect(list.numbers == [10, 5, 3, 2])
  #expect(list.target == 5)
  #expect(list.base == 3)
  let single = try NixProfile.Generations("unknown\n17\n")
  #expect(single.target == single.base)
  #expect(throws: FleetError.self) { try NixProfile.Generations("unknown\n") }
}

@Test func nixClosureCountsSharedReferencesOnce() throws {
  let data = Data(
    """
    /nix/store/a
    /nix/store/b
    {"/nix/store/a":{"narSize":10,"references":["/nix/store/c","/nix/store/d"]},
     "/nix/store/b":{"narSize":20,"references":["/nix/store/c"]},
     "/nix/store/c":{"narSize":40,"references":["/nix/store/c"]},
     "/nix/store/d":{"narSize":30,"references":["/nix/store/a","/nix/store/c"]}}
    """.utf8)
  let diff = try NixComparison(data)
  #expect(diff.beforeSize == 80)
  #expect(diff.afterSize == 60)
  #expect(diff.entries.map(\.change) == [.shared, .removed, .added, .removed])
  #expect(diff.chain(to: diff.entries[0]) == ["/nix/store/b", "/nix/store/c"])
  #expect(diff.chain(to: diff.entries[1]) == ["/nix/store/a", "/nix/store/d"])
}

@Test func nixLegacyInventoryAndMissingReferences() throws {
  let root = "/nix/store/" + String(repeating: "a", count: 32) + "-git-2.47"
  func data(_ references: String) -> Data {
    Data(
      """
      \(root)
      \(root)
      [{"path":"\(root)","narSize":42,"references":[\(references)]}]
      """.utf8)
  }
  let diff = try NixComparison(data(""))
  #expect(diff.entries.map(\.name) == ["git-2.47"])
  #expect(diff.entries.map(\.change) == [.shared])
  #expect(throws: FleetError.self) { try NixComparison(data(#""/nix/store/missing""#)) }
}

@Test func nixLocalProfile() throws {
  guard flakeTool("nix") != nil,
    FileManager.default.fileExists(atPath: "/nix/var/nix/profiles/system")
  else { return }
  let fleet = try Fleet.parse(
    """
    version: 1
    machines:
      local:
        agent: http://localhost:9184
        sync: {preset: nix-darwin, repo: ~/src/config}
    """)
  let machine = try #require(fleet.machines["local"])
  let profile = try #require(NixProfile("local", machine: machine))
  let list = try profile.generations(cancel: Cancellation())
  let diff = try profile.compare(from: list.base, to: list.target, cancel: Cancellation())
  let nix = try #require(flakeTool("nix"))
  let sizes = try Runner.run(
    Command(
      nix,
      [
        "--extra-experimental-features", "nix-command", "path-info", "--closure-size",
        "/nix/var/nix/profiles/system-\(list.target)-link",
      ])
  ).checked()
  #expect(
    sizes.split(whereSeparator: { $0.isWhitespace }).last.flatMap { Int64($0) } == diff.afterSize)
  #expect(diff.beforeSize > 0)
  #expect(diff.afterSize > 0)
  #expect(diff.entries.allSatisfy { !$0.name.isEmpty })
  let same = try profile.compare(from: list.target, to: list.target, cancel: Cancellation())
  #expect(same.entries.allSatisfy { $0.change == .shared })
  #expect(same.afterSize == diff.afterSize)
}
