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

private func dir(_ name: String, _ children: [DiskNode]) -> DiskNode {
  DiskNode(
    name: name, bytes: children.reduce(0) { $0 + $1.bytes }, kind: .directory, children: children)
}
private func file(_ name: String, _ bytes: UInt64) -> DiskNode {
  DiskNode(name: name, bytes: bytes, kind: .file)
}

@Test func aMosaicNestsFoldersBelowTheirNames() {
  let gib: UInt64 = 1 << 30
  let root = dir(
    "home",
    [
      dir("src", [dir("app", [dir("target", [file("a.o", 30 * gib)]), file("main.rs", gib)])]),
      file("movie.mkv", 20 * gib),
    ])
  let tiles = DiskMosaic.layout(
    root, category: .other, in: CGRect(x: 0, y: 0, width: 800, height: 600))
  let src = tiles.first { $0.path == ["src"] }!
  let header = src.header!
  #expect(src.depth == 0 && src.category == .code && header.height == 20)
  let inside = tiles.filter { $0.path.count > 1 }
  #expect(!inside.isEmpty)
  for tile in inside where tile.path.first == "src" {
    #expect(tile.rect.minY >= header.maxY && src.rect.contains(tile.rect))
  }
  let target = tiles.first { $0.path == ["src", "app", "target"] }!
  #expect(target.reclaim == .buildOutput && target.depth == 2)
  #expect(tiles.first { $0.path == ["src", "app", "target", "a.o"] }?.reclaim == .buildOutput)
  #expect(tiles.first { $0.path == ["movie.mkv"] }?.header == nil)
  #expect(
    DiskMosaic.tile(at: target.rect.center, in: tiles)?.path.starts(with: target.path) == true)
}

@Test func aMosaicKeepsTheFirstLevelOnlyWhenAskedTo() {
  let root = dir("home", [dir("src", [file("a", 10), file("b", 5)]), file("c", 5)])
  var options = DiskMosaic.Options()
  options.depth = 1
  let tiles = DiskMosaic.layout(
    root, category: .other, in: CGRect(x: 0, y: 0, width: 400, height: 300), options: options)
  #expect(tiles.map(\.path) == [["src"], ["c"]])
  #expect(tiles.allSatisfy { $0.header == nil })
}

@Test func biggestListsTheTopmostFoldersThatCanGo() {
  let gib: UInt64 = 1 << 30
  let root = dir(
    "home",
    [
      dir(".cache", [dir("cache", [file("x", 5 * gib)])]),
      dir("src", [dir("site", [dir("node_modules", [file("y", 2 * gib)])])]),
      dir("Documents", [dir("tmp", [file("small", 1024)])]),
      dir("Library", [dir("Caches", [file("z", 3 * gib)])]),
    ])
  let found = DiskReclaim.biggest(root)
  #expect(
    found.map(\.path) == [[".cache"], ["Library", "Caches"], ["src", "site", "node_modules"]])
  #expect(found.map(\.bytes) == [5 * gib, 3 * gib, 2 * gib])
  #expect(found.map(\.reason) == [.regenerable, .regenerable, .reinstallable])
  #expect(DiskReclaim.biggest(root, limit: 1).count == 1)
}

@Test func aFolderTakesItsKindAndWhyItCanGoFromAbove() {
  let root = dir(
    "/", [dir("src", [dir("site", [dir("node_modules", [dir("react", [file("a", 1)])])])])])
  let folder = DiskFolder(["src", "site", "node_modules", "react"], in: root)
  #expect(folder.node.name == "react")
  #expect(folder.category == .cache)
  #expect(folder.reclaim == .reinstallable)
  let gone = DiskFolder(["src", "gone"], in: root)
  #expect(gone.node.name == "src")
  #expect(DiskFolder([], in: root).category == .other)
}

extension CGRect {
  fileprivate var center: CGPoint { CGPoint(x: midX, y: midY) }
}

@Test func ringsNestEachFolderWithinItsArc() {
  let root = dir(
    "home",
    [
      dir("src", [dir("app", [file("a", 30), file("b", 10)]), file("c", 20)]),
      file("movie.mkv", 40), file("tiny", 0),
    ])
  let arcs = DiskRings.layout(root, category: .other)
  #expect(
    arcs.map(\.path) == [
      ["src"], ["src", "app"], ["src", "app", "a"], ["src", "app", "b"], ["src", "c"],
      ["movie.mkv"],
    ])
  let src = arcs[0]
  #expect(src.depth == 0 && src.start == 0 && abs(src.end - 0.6) < 1e-9)
  for arc in arcs where arc.path.first == "src" && arc.depth > 0 {
    #expect(arc.start >= src.start && arc.end <= src.end + 1e-9)
  }
  #expect(abs(arcs[5].start - 0.6) < 1e-9 && abs(arcs[5].end - 1) < 1e-9)
  #expect(DiskRings.arc(ring: 1, turn: 0.5, in: arcs)?.path == ["src", "c"])
  #expect(DiskRings.arc(ring: 2, turn: 0.5, in: arcs) == nil)
  #expect(DiskRings.layout(root, category: .other, depth: 1).count == 2)
}
