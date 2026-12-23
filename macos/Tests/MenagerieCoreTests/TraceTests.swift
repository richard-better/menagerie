import Foundation
import Testing

@testable import FleetKit
@testable import MenagerieCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }
private let drv = "/nix/store/wzpflf42a1pv7rw0a1xs0hi5mnkdsfj7-watchman-2026.01.19.00.drv"
private let cowsay = "/nix/store/hi7zsp1yk744ghmiccy56v08rsp8zz6k-cowsay-3.8.4"

/// A local `darwin-rebuild switch --log-format internal-json`, as `Runner`
/// passes it on, with the second each line arrives.
private let rebuild: [(TimeInterval, String)] = [
  (0, "▸ Switch this Mac\n"),
  (0.1, "building the system configuration...\n"),
  (
    0.2,
    #"@nix {"action":"start","id":1,"level":4,"parent":0,"text":"evaluating derivation 'git+file:///mac#darwinConfigurations.m.system'","type":0}"#
      + "\n"
  ),
  (
    0.3,
    #"@nix {"action":"start","fields":["https://github.com/a.tar.gz"],"id":2,"level":4,"parent":0,"text":"downloading 'https://github.com/a.tar.gz'","type":101}"#
      + "\n"
  ),
  (0.5, #"@nix {"action":"result","fields":[1,2,0,0],"id":2,"type":105}"# + "\n"),
  (1, #"@nix {"action":"stop","id":2}"# + "\n"),
  (
    2,
    #"@nix {"action":"msg","level":1,"msg":"\u001b[35;1mwarning:\u001b[0m Git tree '/mac' is dirty"}"#
      + "\n"
  ),
  (6, #"@nix {"action":"stop","id":1}"# + "\n"),
  (7, #"@nix {"action":"start","id":3,"level":0,"parent":0,"text":"","type":102}"# + "\n"),
  (
    7,
    #"@nix {"action":"start","fields":["\#(cowsay)","https://cache.nixos.org"],"id":4,"level":0,"parent":0,"text":"","type":108}"#
      + "\n"
  ),
  (
    7,
    #"@nix {"action":"start","fields":["\#(cowsay)","https://cache.nixos.org","local://"],"id":5,"level":3,"parent":4,"text":"copying path '\#(cowsay)' from 'https://cache.nixos.org'","type":100}"#
      + "\n"
  ),
  (8, #"@nix {"action":"stop","id":5}"# + "\n" + #"@nix {"action":"stop","id":4}"# + "\n"),
  (
    8,
    #"@nix {"action":"start","fields":["\#(drv)","",1,1],"id":6,"level":3,"parent":0,"text":"building '\#(drv)'","type":105}"#
      + "\n"
  ),
  (8.5, #"@nix {"action":"result","fields":["hello from the build"],"id":6,"type":101}"# + "\n"),
  (9, #"@nix {"action":"result","fields":["buildPhase"],"id":6,"type":104}"# + "\n"),
  (20, #"@nix {"action":"result","fields":["installPhase"],"id":6,"type":104}"# + "\n"),
  (21, #"@nix {"action":"stop","id":6}"# + "\n" + #"@nix {"action":"stop","id":3}"# + "\n"),
  (22, "setting up launchd services...\n"),
  (23, "Homebrew bundle...\nUsing ripgrep\n"),
]

private func record(_ lines: [(TimeInterval, String)], finish: TimeInterval) -> JobLog {
  var log = JobLog()
  for (seconds, chunk) in lines { log.append(chunk, at: at(seconds)) }
  log.finish(at: at(finish))
  return log
}
/// Each span as `depth name start-end`, in seconds from the start.
private func outline(_ trace: Trace) -> [String] {
  func depth(_ span: Trace.Span) -> Int {
    var depth = 0
    var parent = span.parent
    while let next = parent {
      depth += 1
      parent = trace.spans[next].parent
    }
    return depth
  }
  func seconds(_ date: Date?) -> String {
    date.map { String(format: "%g", $0.timeIntervalSince(t0)) } ?? "…"
  }
  return trace.spans.map {
    String(repeating: "  ", count: depth($0)) + "\($0.kind.rawValue) \($0.name) "
      + "\(seconds($0.start))-\(seconds($0.end))"
  }
}

@Test func aRebuildsLogBecomesItsSpans() {
  let trace = record(rebuild, finish: 30).trace
  #expect(
    outline(trace) == [
      "step Switch this Mac 0-30",
      "  section building the system configuration 0.1-22",
      "    evaluation Evaluate 0.2-6",
      "      fetch downloading 'https://github.com/a.tar.gz' 0.3-1",
      "    realisation Build 7-21",
      "      downloads Download 7-8",
      "        download cowsay-3.8.4 7-8",
      "      build watchman-2026.01.19.00 8-21",
      "        phase buildPhase 9-20",
      "        phase installPhase 20-21",
      "  section setting up launchd services 22-23",
      "  section Homebrew bundle 23-30",
    ])
  #expect(trace.start == t0 && trace.end == at(30))
  #expect(trace.spans[6].detail == "from https://cache.nixos.org")
  #expect(trace.spans[7].detail == "building '\(drv)'")
}

@Test func theLogShowsWhatNixWouldHavePrinted() {
  #expect(
    record(rebuild, finish: 30).text.text == """
      ▸ Switch this Mac
      building the system configuration...
      warning: Git tree '/mac' is dirty
      copying path '\(cowsay)' from 'https://cache.nixos.org'...
      building '\(drv)'...
      setting up launchd services...
      Homebrew bundle...
      Using ripgrep

      """)
}

@Test func plainTextShowsAsItArrivesAndNixWaitsForItsLine() {
  var log = JobLog()
  log.append("Pushing", at: at(0))
  #expect(log.text.text == "Pushing")
  log.append(" commits\n@ni", at: at(1))
  #expect(log.text.text == "Pushing commits\n")
  log.append(#"x {"action":"msg","level":0,"msg":"error: broke"}"# + "\n", at: at(2))
  #expect(log.text.text == "Pushing commits\nerror: broke\n")
  log.append("@nope", at: at(3))
  #expect(log.text.text == "Pushing commits\nerror: broke\n@nope")
  log.finish(at: at(4))
  #expect(log.text.text == "Pushing commits\nerror: broke\n@nope")
}

@Test func spansStillRunningEndWithTheJob() {
  let trace = record(
    [
      (0, "▸ Switch this Mac\n"),
      (1, #"@nix {"action":"start","id":3,"level":0,"parent":0,"text":"","type":102}"# + "\n"),
      (
        2,
        #"@nix {"action":"start","fields":["\#(drv)"],"id":6,"level":3,"parent":0,"text":"building","type":105}"#
          + "\n"
      ),
    ], finish: 5
  ).trace
  #expect(
    outline(trace) == [
      "step Switch this Mac 0-5", "  realisation Build 1-5", "    build watchman-2026.01.19.00 2-5",
    ])
}

@Test func aNewStepEndsTheLastAndItsSection() {
  let trace = record(
    [(0, "▸ Push\n"), (1, "Pulling the checkout...\n"), (4, "▸ Switch\n")], finish: 9
  ).trace
  #expect(
    outline(trace) == [
      "step Push 0-4", "  section Pulling the checkout 1-4", "step Switch 4-9",
    ])
}

@Test func downloadsRunningTogetherShareOneSpanUntilTheLastEnds() {
  func substitute(_ id: Int, _ name: String) -> String {
    #"@nix {"action":"start","fields":["/nix/store/hi7zsp1yk744ghmiccy56v08rsp8zz6k-\#(name)"],"id":\#(id),"level":0,"parent":0,"text":"","type":108}"#
      + "\n"
  }
  let trace = record(
    [
      (0, #"@nix {"action":"start","id":1,"level":0,"parent":0,"text":"","type":102}"# + "\n"),
      (1, substitute(2, "a")), (2, substitute(3, "b")),
      (3, #"@nix {"action":"stop","id":2}"# + "\n"),
      (5, #"@nix {"action":"stop","id":3}"# + "\n"),
      (6, substitute(4, "c")),
    ], finish: 8
  ).trace
  #expect(
    outline(trace) == [
      "realisation Build 0-8", "  downloads Download 1-8", "    download a 1-3",
      "    download b 2-5", "    download c 6-8",
    ])
}

@Test func linesReplayedFromBeforeTheirStepStretchItBack() {
  var log = JobLog()
  log.append("▸ Following the sync already running on server\n", at: at(100))
  log.append(line: "Pulling the checkout...", at: at(10))
  log.append(line: "done", at: at(20))
  log.finish(at: at(110))
  #expect(
    outline(log.trace) == [
      "step Following the sync already running on server 10-110",
      "  section Pulling the checkout 10-110",
    ])
}

@Test func storePathsAreNamedWithoutTheirHash() {
  #expect(TraceRecorder.storeName(drv, dropping: ".drv") == "watchman-2026.01.19.00")
  #expect(TraceRecorder.storeName(cowsay) == "cowsay-3.8.4")
  #expect(TraceRecorder.storeName("/tmp/plain-name") == "plain-name")
}

@Test func cacheQueriesShowTogetherAsOneSpan() {
  func query(_ id: Int, cache: String) -> String {
    #"@nix {"action":"start","fields":["\#(cowsay)","\#(cache)"],"id":\#(id),"level":4,"parent":0,"text":"querying info about '\#(cowsay)' on '\#(cache)'","type":109}"#
      + "\n"
  }
  let trace = record(
    [
      (0, "▸ Switch\n"), (1, query(1, cache: "https://cache.nixos.org")),
      (1, query(2, cache: "https://nix-community.cachix.org")),
      (
        2,
        #"@nix {"action":"start","fields":["https://cache.nixos.org/x.narinfo"],"id":3,"level":4,"parent":1,"text":"downloading","type":101}"#
          + "\n"
      ),
      (3, #"@nix {"action":"stop","id":3}"# + "\n" + #"@nix {"action":"stop","id":1}"# + "\n"),
      (9, #"@nix {"action":"stop","id":2}"# + "\n"),
    ], finish: 10
  ).trace
  #expect(outline(trace) == ["step Switch 0-10", "  cacheQueries Check binary caches 1-9"])
}

@Test func aLineTooLongToKeepIsShownAndGivesTheTraceNothing() {
  var log = JobLog()
  let long = String(repeating: "x", count: JobLog.longestLine)
  log.append("@nix " + long, at: at(0))
  log.append(long + " more...", at: at(1))
  #expect(log.text.text.hasSuffix("x more..."))
  log.append("\nsetting up launchd services...\n", at: at(2))
  #expect(log.text.text.hasSuffix("x more...\nsetting up launchd services...\n"))
  log.append(line: "@nix " + long, at: at(3))
  log.finish(at: at(4))
  #expect(log.text.text.hasSuffix("services...\n@nix " + long + "\n"))
  #expect(outline(log.trace) == ["section setting up launchd services 2-4"])
}

@Test func aSyncTimesItsOwnWork() {
  let log = record(
    [
      (0, "▸ Pull and switch box\n"),
      (0, "Pulling the checkout...\n"),
      (2, #"@menagerie {"start":"up","name":"Start services","kind":"deploy"}"# + "\n"),
      (2, #"@menagerie {"start":"web","name":"web","parent":"up"}"# + "\n"),
      (3, #"@menagerie {"start":"db","parent":"up","kind":"sing"}"# + "\n"),
      (4, "waiting for the database...\n"),
      (5, #"@menagerie {"stop":"web"}"# + "\n" + #"@menagerie {"stop":"never"}"# + "\n"),
      (6, #"@menagerie {"stop":"up"}"# + "\n"),
      (7, "@menagerie nonsense\n"),
      (8, #"@menagerie {"start":"left","name":"Left open"}"# + "\n"),
    ], finish: 9)
  let spans = log.trace.spans
  #expect(
    spans.map(\.name) == [
      "Pull and switch box", "Pulling the checkout", "Start services", "web", "db", "Left open",
    ])
  #expect(spans.map(\.parent) == [nil, 0, 0, 2, 2, 0])
  #expect(spans.dropFirst().map { $0.duration(at: at(9)) } == [2, 4, 3, 3, 1])
  #expect(spans.dropFirst(2).map(\.work) == [.deploy, .other, .other, .other])
  #expect(log.text.text.contains("Start services...\nweb...\ndb...\nwaiting for the database...\n"))
  #expect(log.text.text.contains("@menagerie nonsense\n"))
  #expect(!log.text.text.contains("stop"))
}

@Test func anEventSplitBetweenChunksIsNotShown() {
  var log = JobLog()
  for piece in ["@men", "agerie {\"start\":\"a\",", "\"name\":\"Go\"}\n@", "me\n"] {
    log.append(piece, at: at(0))
  }
  #expect(log.trace.spans.map(\.name) == ["Go"])
  #expect(log.text.text == "Go...\n@me\n")
}
