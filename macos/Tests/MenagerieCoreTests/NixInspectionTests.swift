import Foundation
import Testing

@testable import MenagerieCore

@Test func nixInspectionLive() throws {
  guard let file = ProcessInfo.processInfo.environment["MENAGERIE_TEST_NIX_FLEET"] else { return }
  let fleet = try Fleet.load(path: file)
  let name = Deployment.hostname
  let cancel = Cancellation()
  let evaluation = try NixEvaluation(fleet: fleet, name: name, cancel: cancel)
  let graph = try FlakeGraph(FlakeLock.read(try #require(fleet.repoPath)))
  print("lock nodes", graph.links.count)
  let result = try evaluation.plan(cancel: cancel)
  print("builds", result.builds.count, "downloads", result.downloads.count)
  let options = try evaluation.options(cancel: cancel)
  print("options", options.count)
  #expect(!options.isEmpty)
  let store = try evaluation.profile.store(cancel: cancel)
  print("store", store.total, store.active, store.older, store.dead, store.generations)
  #expect(store.total > 0)
  #expect(store.current != nil)
}

@Test func nixSharedRetention() throws {
  let scan = [
    "/profiles/system\nsystem-3-link\n/live\n123 /profiles/system-1-link\n",
    "/profiles/system-1-link -> /old\n/profiles/system-2-link -> /second\n/profiles/system-3-link -> /live\n/result -> /other",
    "/dead\n", "keep-derivations = true\nkeep-outputs = true",
    """
    {"/old":{"narSize":1,"references":["/shared","/other"]},
    "/second":{"narSize":2,"references":["/shared"]},
    "/shared":{"narSize":4,"references":[],"deriver":"/drv"},
    "/drv":{"narSize":8,"references":[]},
    "/live":{"narSize":16,"references":[]},
    "/other":{"narSize":32,"references":[]},
    "/dead":{"narSize":64,"references":[]}}
    """,
  ].joined(separator: "\0")
  let store = try NixStore(Data(scan.utf8))
  #expect(store.dates[1]?.timeIntervalSince1970 == 123)
  #expect(store.total == 127)
  #expect(store.active == 16)
  #expect(store.dead == 64)
  #expect(store.additional(removing: [1]) == 1)
  #expect(store.additional(removing: [1, 2]) == 15)
  #expect(store.additional(removing: [3]) == 0)
}

@Test func nixPlanReadsBothKinds() throws {
  let plan = try NixEvaluation.Plan(
    """
    this derivation will be built:
      /nix/store/abc-tool.drv
    these 2 paths will be fetched (2 MiB download, 4 MiB unpacked):
      /nix/store/def-lib
      /nix/store/ghi-doc
    """, commit: "abc")
  #expect(plan.builds == ["/nix/store/abc-tool.drv"])
  #expect(plan.downloads.count == 2)
  #expect(plan.transfer == "2 MiB download, 4 MiB unpacked")
}

@Test func nixGraphFollows() throws {
  let graph = try FlakeGraph(
    FlakeLock(
      """
      {"root":"root","nodes":{"root":{"inputs":{"pkg":"nixpkgs","tool":"tools"}},
      "nixpkgs":{"locked":{"repo":"nixpkgs","rev":"123","lastModified":1234}},
      "tools":{"locked":{},"inputs":{"base":["pkg"]}}}}
      """))
  #expect(graph.modified["nixpkgs"]?.timeIntervalSince1970 == 1234)
  #expect(graph.links["tools"]?.first?.target == "nixpkgs")
  #expect(graph.links["tools"]?.first?.follows == "pkg")
}

@Test func nixPackageVersions() throws {
  let hash = "/nix/store/" + String(repeating: "0", count: 32) + "-"
  let changes = PackageChange.changes([
    .init(id: hash + "git-lfs-3.1", size: 9, change: .removed),
    .init(id: hash + "git-lfs-3.2", size: 15, change: .added),
  ])
  #expect(changes.first?.id == "git-lfs")
  #expect(changes.first?.delta == 6)
  #expect(changes.first?.label == "3.1 → 3.2")
}

@Test func nixNeighborsRespectGenerationAndSkipSelf() throws {
  let comparison = try NixComparison(
    Data(
      """
      /nix/store/a
      /nix/store/b
      {"/nix/store/a":{"narSize":1,"references":["/nix/store/c"]},
      "/nix/store/b":{"narSize":1,"references":["/nix/store/c"]},
      "/nix/store/c":{"narSize":1,"references":["/nix/store/c"]}}
      """.utf8))
  #expect(comparison.neighbors(of: "/nix/store/c", reverse: true, older: true) == ["/nix/store/a"])
  #expect(comparison.neighbors(of: "/nix/store/c", reverse: true, older: false) == ["/nix/store/b"])
  #expect(comparison.neighbors(of: "/nix/store/c", reverse: false, older: false).isEmpty)
}

@Test func nixVersionsRetainSharedPackages() {
  let changes = PackageChange.changes([
    .init(id: "/nix/store/a-foo-1", size: 2, change: .shared),
    .init(id: "/nix/store/b-foo-2", size: 3, change: .added),
  ])
  #expect(changes.first?.label == "1 → 1, 2")
  #expect(changes.first?.delta == 3)
}

@Test func nixPlanDistinguishesUnrecognizedOutputFromNoWork() throws {
  #expect(try NixEvaluation.Plan("unfamiliar output", commit: "a").hasUnclassifiedOutput)
  #expect(try !NixEvaluation.Plan("", commit: "a").hasUnclassifiedOutput)
}

@Test func nixPackageSummariesKeepAllOutputsInTheDetail() throws {
  let change = try #require(
    PackageChange.changes([
      .init(id: "/nix/store/a-foo-1", size: 2, change: .removed),
      .init(id: "/nix/store/b-foo-2", size: 3, change: .added),
      .init(id: "/nix/store/c-foo-2-lib", size: 4, change: .added),
    ]).first)
  #expect(change.label == "1 → 2")
  #expect(change.new.count == 2)
  #expect(change.delta == 5)
}
