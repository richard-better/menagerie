import Foundation
import MenagerieCore
import SwiftUI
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
  let mac = try JSONDecoder().decode(
    SystemInfo.self,
    from: Data(#"{"os": "Darwin", "os_version": "27.2", "uptime_s": 1015473}"#.utf8))
  #expect(unsyncedSubtitle(fleet.machines["agent"]!, system: mac) == "macOS 27.2 · up 11d")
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
  // The phone has no checkout, so it counts from the branch.
  #expect(
    driftDescription(.drift(ahead: 0, behind: 4, dirty: false), reference: "main")
      == "4 commits behind main")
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

/// A tangled history: a long-running branch merged both ways, a criss-cross,
/// an octopus merge, and a tip that only a machine has.
private let tangled = [
  commit("local2", "local1"), commit("local1", "merge-lr"), commit("hotfix", "merge-x1"),
  commit("shipped", "merge-lr"), commit("merge-lr", "merge-x2", "lr-finish"),
  commit("lr-finish", "x2-into"), commit("merge-x2", "merge-x1", "x2-into"),
  commit("x2-into", "cross-two", "criss-one"), commit("merge-x1", "octopus", "x1-into"),
  commit("x1-into", "criss-one", "cross-two"), commit("cross-two", "lr-sync"),
  commit("lr-sync", "lr-overlays", "octopus"), commit("lr-overlays", "lr-split"),
  commit("lr-split", "server"), commit("criss-one", "octopus"),
  commit("octopus", "topic-merge", "o3", "o2", "o1"), commit("o3", "topic-merge"),
  commit("o2", "topic-merge"), commit("o1", "topic-merge"),
  commit("topic-merge", "cask", "skill-b"), commit("skill-b", "skill-a"),
  commit("skill-a", "server"), commit("cask", "editor"), commit("editor", "server"),
  commit("server", "initial"), commit("initial"),
]

@Test func everyLineLeavingARowArrivesAtTheNext() {
  let history = CommitHistory(tangled)
  #expect(history.entries.allSatisfy { $0.dotOffset != nil })
  for (row, next) in zip(history.entries, history.entries.dropFirst()) {
    let bottom = row.lines.compactMap(\.parentIndex)
    let top = next.lines.compactMap(\.childIndex)
    #expect(Set(bottom) == Set(top), "\(row.commit.hash) -> \(next.commit.hash)")
  }
  #expect(history.entries.first?.lines.allSatisfy { $0.childIndex == nil } == true)
  #expect(history.entries.last?.lines.allSatisfy { $0.parentIndex == nil } == true)
}

@Test func lanesCompactOnceBranchesEnd() {
  let history = CommitHistory(tangled)
  let columns = history.entries.map(\.columns)
  // The octopus needs five columns at its widest, and the shared root needs one.
  #expect(columns.max() == 5)
  #expect(columns.suffix(2) == [1, 1])
}

@Test func aBranchKeepsItsColourAlongItsLine() {
  let history = CommitHistory([commit("c", "b"), commit("b", "a"), commit("a")])
  #expect(history.entries.map(\.dotOffset) == [0, 0, 0])
  #expect(Set(history.entries.flatMap(\.lines).map(\.colorIndex)) == [0])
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

@Test func sidewaysGraphSegmentsBecomeCurvesAndVerticalOnesStayLines() {
  var path = Path()
  path.move(to: .zero)
  path.addLine(to: CGPoint(x: 0, y: 10))
  path.addLine(to: CGPoint(x: 12, y: 26))
  var kinds: [String] = []
  func record(_ element: Path.Element) {
    switch element {
    case .move: kinds.append("move")
    case .line: kinds.append("line")
    case .curve(let to, let control1, let control2):
      kinds.append("curve")
      // Leaves and arrives vertically.
      #expect(control1.x == 0 && control2.x == 12 && to == CGPoint(x: 12, y: 26))
    default: kinds.append("other")
    }
  }
  path.roundingDiagonals().forEach(record)
  #expect(kinds == ["move", "line", "curve"])
}

@Test func aPageOfSettingsIsRememberedByName() {
  for pane in SettingsPane.general + [.plugins, .plugin("nord-exit")] {
    #expect(SettingsPane(rawValue: pane.rawValue) == pane)
  }
  #expect(SettingsPane(rawValue: "gone") == nil)
}

/// The approval sheet shows what will run, whatever the settings hold.
@Test func commandsShowWhatIsSetAsTheWordsTheyAre() throws {
  let plugin = try JSONDecoder().decode(
    LocalPlugin.self,
    from: Data(
      """
      {"id": "p", "on": false, "scripts": {}, "digest": "d",
       "run": ["./run", "{settings.a}", "{settings.b}", "{settings.gone}"],
       "settings": [{"name": "a", "label": "{settings.a}", "kind": "text", "options": []},
                    {"name": "b", "label": "x› --safe ‹y", "kind": "text", "options": []}],
       "values": {"a": "{settings.b}", "b": "1; rm 2"}}
      """.utf8))
  #expect(
    String(plugin.commandsAsSet.characters)
      == "./run {settings.b} '1; rm 2' {settings.gone}")
}
