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
