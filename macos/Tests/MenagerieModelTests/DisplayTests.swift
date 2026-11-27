import Foundation
import MenagerieCore
import Testing

@testable import Menagerie

@Test func subtitlesDescribeManagementAndUseHumanUptime() throws {
  let fleet = try Fleet.parse(
    """
    version: 1
    machines:
      managed: {sync: {preset: nix-darwin}}
      agent: {agent: 'http://localhost:9184'}
      unmanaged: {}
    """)
  #expect(
    machineSubtitle(fleet.machines["managed"]!, uptime: 500 * 3600) == "nix-darwin sync · up 20d")
  #expect(
    machineSubtitle(fleet.machines["managed"]!, uptime: 47 * 3600) == "nix-darwin sync · up 47h")
  #expect(
    machineSubtitle(fleet.machines["managed"]!, uptime: 48 * 3600) == "nix-darwin sync · up 2d")
  #expect(machineSubtitle(fleet.machines["agent"]!, uptime: nil) == "No sync configured")
  #expect(machineSubtitle(fleet.machines["unmanaged"]!, uptime: nil) == "Not managed by Menagerie")
}

@Test func loadAxesDescribeTheSelectedTimeWindow() {
  #expect(loadAxisLabels(hours: 24) == ["-24h", "-18h", "-12h", "-6h", "now"])
  #expect(loadAxisLabels(hours: 1) == ["-60m", "-45m", "-30m", "-15m", "now"])
}

@Test func driftReadsAsWords() {
  #expect(
    driftDescription(.drift(ahead: 0, behind: 1, dirty: false)) == "1 commit behind your checkout")
  #expect(
    driftDescription(.drift(ahead: 2, behind: 3, dirty: false))
      == "3 commits behind your checkout, 2 commits ahead of your checkout")
  #expect(driftDescription(.inSync(dirty: false)) == nil)
  #expect(
    machineAccessibilityLabel("box", status: .drift(ahead: 0, behind: 1, dirty: false))
      == "box, online, 1 commit behind your checkout")
  #expect(machineAccessibilityLabel("phone", status: .noAgent) == "phone")
}

@Test func loadHistoryBucketsTheWindowAndIgnoresOutsiders() {
  let hour: Int64 = 3_600_000
  let history = LoadHistory(
    samples: [
      .init(at: 10 * hour, value: 1), .init(at: 10 * hour, value: 3),
      .init(at: 9 * hour + hour / 2, value: 2), .init(at: 8 * hour, value: 9),
      .init(at: 11 * hour, value: 7),
    ],
    now: 10 * hour, hours: 1)
  // The newest column keeps its highest sample; the future and the expired are dropped.
  #expect(history.columns(3) == [2: 3, 1: 2])
  #expect(history.peak == 3)
  #expect(history.age(ofColumn: 0, of: 3) == hour && history.age(ofColumn: 2, of: 3) == 0)
  #expect(LoadHistory(samples: [.init(at: .min, value: 1)], now: .max, hours: 1).peak == 0)
}

@Test func memoryCountsInBinaryUnitsAndDisksInDecimal() throws {
  let gib: UInt64 = 1 << 30
  let usage = try JSONDecoder().decode(
    Usage.self, from: Data(#"{"used_bytes": \#(4 * gib), "total_bytes": \#(16 * gib)}"#.utf8))
  #expect(usageText(usage, memory: true, locale: Locale(identifier: "en_US")).hasSuffix("of 16 GB"))
  #expect(
    usageText(usage, memory: false, locale: Locale(identifier: "en_US")).hasSuffix("of 17.18 GB"))
  #expect(usageColor(0.5) == Palette.ink && usageColor(0.9) == Palette.amber)
}

@Test func downServicesAreRecognised() {
  #expect(serviceIsDown("down · connection refused"))
  #expect(!serviceIsDown("up · 20 ms"))
}

@Test func setMembershipBindsLikeABoolean() {
  var set: Set<String> = ["a"]
  set[contains: "b"] = true
  set[contains: "a"] = false
  #expect(set == ["b"] && set[contains: "b"] && !set[contains: "a"])
}

private func commit(_ hash: String, _ parents: String...) -> GitHistory.Commit {
  GitHistory.Commit(hash: hash, parents: parents, subject: hash, date: .now)
}

@Test func linearHistoryStaysInOneLane() {
  let graph = CommitGraph([commit("c", "b"), commit("b", "a"), commit("a")])
  #expect(graph.width == 1)
  #expect(graph.rows.map(\.lane) == [0, 0, 0])
  #expect(graph.rows.map(\.fromAbove) == [false, true, true])
  #expect(graph.rows.map(\.toBelow) == [true, true, false])
}

@Test func mergesForkAndBranchesJoin() {
  // m merges b2 into a2; both branches start from a1.
  let graph = CommitGraph([
    commit("m", "a2", "b2"), commit("b2", "a1"), commit("a2", "a1"), commit("a1"),
  ])
  #expect(graph.width == 2)
  #expect(graph.rows[0] == .init(lane: 0, toBelow: true, forks: [1]))
  #expect(graph.rows[1] == .init(lane: 1, fromAbove: true, toBelow: true, through: [0]))
  #expect(graph.rows[2] == .init(lane: 0, fromAbove: true, toBelow: true, through: [1]))
  #expect(graph.rows[3] == .init(lane: 0, fromAbove: true, joins: [1]))
}

@Test func separateTipsTakeTheirOwnLanes() {
  // A machine built from a commit origin no longer has: two tips, one root.
  let graph = CommitGraph([commit("o", "r"), commit("x", "r"), commit("r")])
  #expect(graph.rows.map(\.lane) == [0, 1, 0])
  #expect(graph.rows[2].joins == [1])
}

@Test func missingCommitsAreUpstreamOnlyAncestors() {
  let history = GitHistory(
    commits: [commit("c", "b"), commit("x", "a"), commit("b", "a"), commit("a")], branch: "main",
    upstream: "c", head: "c")
  #expect(history.missing(from: "a") == ["b", "c"])
  #expect(history.missing(from: "x") == ["b", "c"])
  #expect(history.missing(from: "c").isEmpty)
  #expect(history.missing(from: "unknown").isEmpty)
}
