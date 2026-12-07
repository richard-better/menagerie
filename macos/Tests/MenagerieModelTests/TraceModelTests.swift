import Foundation
import Testing

@testable import Menagerie
@testable import MenagerieCore

@Test func theSummarySaysWhereTheTimeWent() {
  let parts = TraceOutline.summary(syncTrace(), now: at(40))
  #expect(parts.map(\.part) == [.evaluate, .caches, .build, .activate, .other])
  #expect(parts.map(\.seconds) == [10, 7, 10, 9, 4])
}

@Test func collapsedSpansHideWhatIsInside() {
  let trace = syncTrace()
  let open = TraceOutline.rows(trace, expanded: TraceOutline.opensAtFirst)
  #expect(
    open.map { String(repeating: " ", count: $0.depth) + $0.span.name } == [
      "Push checkout commits", "Switch this Mac", " building the system configuration",
      "  Evaluate", "  Check binary caches", "  Build", "   a", " setting up launchd services",
      " Homebrew bundle",
    ])
  let closed = TraceOutline.rows(trace) { $0.kind != .step }
  #expect(closed.map(\.span.name) == ["Push checkout commits", "Switch this Mac"])
  #expect(closed.map(\.hasChildren) == [false, true])
}

@Test func durationsReadAtAGlance() {
  #expect(
    [0.2, 9, 59.6, 245, 3725].map(durationText) == ["<1s", "9s", "1m 00s", "4m 05s", "1h 02m"])
  #expect(TraceAxis.ticks(40) == [0, 10, 20, 30])
  #expect(TraceAxis.ticks(1700) == [0, 600, 1200])
}

@MainActor @Test func aSavedTraceOpensInFocus() throws {
  let traces = TraceStore()
  let id = UUID()
  traces.add(
    TraceStore.Record(
      id: id, fleet: Fleet.path, machine: "test", action: .sync, generation: 7, start: at(0),
      duration: 40),
    trace: syncTrace())
  let model = Model(traces: traces)
  model.showTrace(id)
  #expect(model.focus == .trace(id) && model.openedTrace?.trace == syncTrace())
  model.showTrace(UUID())
  #expect(model.focus == .trace(id))
}
