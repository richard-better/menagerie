import Foundation
import MenagerieCore
import Synchronization
import Testing

@testable import Menagerie

private func report(scanning: Bool, scanned: Bool) throws -> DiskReport {
  let last =
    scanned
    ? """
    {"root": "/", "started": 1, "finished": 2, "disk": null, "files": 1, "unreadable": 0,
     "tree": {"name": "/", "bytes": 4, "kind": "directory", "children": [
       {"name": "a", "bytes": 4, "kind": "directory", "children": [
         {"name": "b", "bytes": 4, "kind": "file"}]}]}}
    """ : "null"
  let progress = scanning ? #"{"started": 1, "files": 7, "bytes": 8}"# : "null"
  let json = #"{"now": 3, "scanning": \#(progress), "error": null, "last": \#(last)}"#
  return try JSONDecoder().decode(DiskReport.self, from: Data(json.utf8))
}

@MainActor @Test func aDiskNeverScannedIsScannedAndFollowedToTheEnd() async throws {
  let model = Model()
  model.fleet = try Fleet.parse("version: 1\nmachines: {m: {agent: 'http://localhost:9184'}}")
  model.selected = "m"
  model.focus = .disk
  let asked = Mutex(0)
  let started = Mutex(0)
  let never = try report(scanning: false, scanned: false)
  let running = try report(scanning: true, scanned: false)
  let done = try report(scanning: false, scanned: true)
  model.followDisk(
    "m", scan: false, every: .milliseconds(1),
    report: { _ in
      asked.withLock { $0 += 1 }
      return asked.withLock { $0 } == 1 ? never : asked.withLock { $0 } < 4 ? running : done
    },
    start: { _ in
      started.withLock { $0 += 1 }
      return running
    })
  await model.diskFollower?.value
  #expect(started.withLock { $0 } == 1)
  #expect(asked.withLock { $0 } == 4)
  #expect(model.disks["m"]?.report?.last?.files == 1)
  #expect(model.disks["m"]?.report?.scanning == nil)
}

@MainActor @Test func leavingTheDiskStopsFollowingIt() async throws {
  let model = Model()
  model.fleet = try Fleet.parse("version: 1\nmachines: {m: {agent: 'http://localhost:9184'}}")
  model.selected = "m"
  model.focus = .disk
  let asked = Mutex(0)
  let running = try report(scanning: true, scanned: true)
  model.followDisk(
    "m", scan: true, every: .milliseconds(20), report: { _ in running },
    start: { _ in
      asked.withLock { $0 += 1 }
      return running
    })
  model.focus = nil
  await model.diskFollower?.value
  #expect(asked.withLock { $0 } == 1)
}

@MainActor @Test func aScanLostTrackOfCanBeScannedAgain() async throws {
  let model = Model()
  model.fleet = try Fleet.parse("version: 1\nmachines: {m: {agent: 'http://localhost:9184'}}")
  model.selected = "m"
  model.focus = .disk
  let running = try report(scanning: true, scanned: false)
  let done = try report(scanning: false, scanned: true)
  model.followDisk(
    "m", scan: true, every: .milliseconds(1),
    report: { _ in throw FleetError("offline") }, start: { _ in running })
  await model.diskFollower?.value
  #expect(model.disks["m"]?.error == "offline")
  #expect(model.disks["m"]?.report?.scanning == nil)
  model.followDisk("m", scan: true, report: { _ in done }, start: { _ in done })
  await model.diskFollower?.value
  #expect(model.disks["m"]?.error == nil)
  #expect(model.disks["m"]?.report?.last != nil)
}

@MainActor @Test func anAgentWithoutDisksSaysSo() async throws {
  let model = Model()
  model.fleet = try Fleet.parse("version: 1\nmachines: {m: {agent: 'http://localhost:9184'}}")
  model.selected = "m"
  model.focus = .disk
  model.followDisk(
    "m", scan: false, report: { _ in throw FleetError("too old") },
    start: { _ in throw FleetError("") })
  await model.diskFollower?.value
  #expect(model.disks["m"]?.error == "too old")
}
