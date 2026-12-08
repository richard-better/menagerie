import CoreGraphics
import Foundation
import Testing

@testable import MenagerieCore

@Test func aTreemapFillsItsRectangleInProportion() {
  let rect = CGRect(x: 10, y: 20, width: 600, height: 400)
  let sizes: [Double] = [500, 250, 120, 80, 30, 15, 5, 0]
  let frames = Treemap.layout(sizes, in: rect)
  let total = sizes.reduce(0, +)
  for (size, frame) in zip(sizes, frames) {
    let expected = Double(rect.width * rect.height) * size / total
    #expect(abs(Double(frame.width * frame.height) - expected) < 0.01)
    if size > 0 { #expect(rect.insetBy(dx: -0.01, dy: -0.01).contains(frame)) }
  }
  #expect(frames.last == .zero)
  for i in frames.indices {
    for j in frames.indices where i < j {
      let overlap = frames[i].intersection(frames[j])
      #expect(overlap.isNull || overlap.width * overlap.height < 0.01)
    }
  }
  // Squarified tiles stay close to square.
  let worst = frames.prefix(4).map { max($0.width / $0.height, $0.height / $0.width) }.max()!
  #expect(worst < 3)
}

@Test func aTreemapOfNothingIsEmpty() {
  #expect(Treemap.layout([], in: CGRect(x: 0, y: 0, width: 10, height: 10)).isEmpty)
  #expect(Treemap.layout([0, 0], in: CGRect(x: 0, y: 0, width: 10, height: 10)) == [.zero, .zero])
  #expect(Treemap.layout([1], in: .zero) == [.zero])
}

@Test func aDiskReportReadsWhatAnAgentLeavesOut() throws {
  let json = """
    {"now": 5, "scanning": null, "error": null, "last": {
      "root": "/", "started": 1, "finished": 2, "disk": {"used_bytes": 9, "total_bytes": 10},
      "files": 3, "unreadable": 0,
      "tree": {"name": "/", "bytes": 9, "kind": "directory", "children": [
        {"name": "a", "bytes": 6, "kind": "directory", "children": [
          {"name": "b", "bytes": 5, "kind": "file"}, {"name": "", "bytes": 1, "kind": "rest", "count": 4}]},
        {"name": "c", "bytes": 3, "kind": "file"}]}}}
    """
  let report = try JSONDecoder().decode(DiskReport.self, from: Data(json.utf8))
  let scan = try #require(report.last)
  #expect(scan.excluded.isEmpty)
  #expect(scan.tree.children.map(\.name) == ["a", "c"])
  #expect(scan.tree.descendant(["a"])?.children.last?.count == 4)
  #expect(scan.tree.descendant(["a", "b"])?.kind == .file)
  #expect(scan.tree.descendant(["missing"]) == nil)
  // A folder gone from a new scan opens the nearest one left; a file is no
  // folder to open.
  #expect(scan.tree.reachable(["a", "gone", "deeper"]) == ["a"])
  #expect(scan.tree.reachable(["a", "b"]) == ["a"])
}

@Test func anEntryTakesItsNamesKindElseItsFolders() {
  func node(_ name: String, _ children: [DiskNode] = []) -> DiskNode {
    DiskNode(name: name, bytes: 1, kind: children.isEmpty ? .file : .directory, children: children)
  }
  #expect(DiskCategory.of(node("node_modules"), in: .code) == .cache)
  #expect(DiskCategory.of(node("Library"), in: .other) == .system)
  #expect(DiskCategory.of(node("lib.rs"), in: .code) == .code)
  #expect(DiskCategory.of(node("clip.MOV"), in: .documents) == .media)
  // A folder no name places takes its biggest entries' kind.
  #expect(
    DiskCategory.of(node("world", [node("notes.txt"), node(".git", [node("x")])]), in: .other)
      == .git)
  #expect(DiskCategory.of(node("misc", [node("a")]), in: .other) == .other)
  // The biggest entry decides, even when its kind is found further down.
  let films = DiskNode(
    name: "stuff", bytes: 101, kind: .directory,
    children: [
      DiskNode(name: "2024", bytes: 100, kind: .directory, children: [node("Movies", [node("a")])]),
      node("report.pdf"),
    ])
  #expect(DiskCategory.of(films, in: .other) == .media)
  #expect(DiskCategory.of(DiskNode(name: "", bytes: 1, kind: .rest), in: .media) == .media)
}

@Test func aScanUnderWayCarriesWhatItHasMeasured() throws {
  let json = """
    {"now": 5, "last": null, "error": null, "scanning": {"started": 1, "files": 2, "bytes": 3,
     "tree": {"name": "/", "bytes": 3, "kind": "directory", "children": [
       {"name": "a", "bytes": 3, "kind": "directory"}]}}}
    """
  let report = try JSONDecoder().decode(DiskReport.self, from: Data(json.utf8))
  #expect(report.scanning?.tree?.children.first?.name == "a")
  let older =
    #"{"now": 5, "last": null, "error": null, "scanning": {"started": 1, "files": 2, "bytes": 3}}"#
  #expect(try JSONDecoder().decode(DiskReport.self, from: Data(older.utf8)).scanning?.tree == nil)
}
