import Foundation
import Testing

@testable import FleetKit

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

@Test func stampedLinesCarryTheMachinesTimeAndPlainLogsPassThrough() {
  var stamped = StampedLines()
  #expect(stamped.feed("menagerie-ti") == [])
  #expect(
    stamped.feed("med 1\n1800000000 one\n1800000002 two\n18000") == [
      .line("one", t0), .line("two", at(2)),
    ])
  #expect(stamped.feed("00003 \n1800000004 last") == [.line("", at(3))])
  #expect(stamped.finish() == [.line("last", at(4))])
  var plain = StampedLines()
  #expect(plain.feed("menu\n") == [.text("menu\n")])
  #expect(plain.feed("more") == [.text("more")])
  var short = StampedLines()
  #expect(short.feed("men") == [])
  #expect(short.finish() == [.text("men")])
}
