import Foundation
import MenagerieCore
import Synchronization

/// The traces of finished jobs, kept on disk with the generation each built,
/// so the history can say how long a generation took and show where the time
/// went. An index names them; each trace is a file of its own, read when shown.
final class TraceStore: Sendable {
  struct Record: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    /// The fleet file the machine is named in.
    var fleet: String
    var machine: String
    var action: Deployment.Action
    /// Why it failed; nil when it succeeded.
    var failure: String?
    /// The generation a successful build made, when the machine reported it.
    var generation: UInt64?
    var start: Date
    var duration: TimeInterval
  }
  /// The most traces kept for each machine, the newest.
  static let perMachine = 20
  private let directory: URL?
  private let state: Mutex<(records: [Record], traces: [UUID: Trace])>
  /// Reads the index in `directory`; with none, traces live only as long as the store.
  init(directory: URL? = nil) {
    self.directory = directory
    let saved = directory.flatMap { try? Data(contentsOf: $0.appendingPathComponent("index.json")) }
      .flatMap { try? JSONDecoder().decode([Record].self, from: $0) }
    state = Mutex((saved ?? [], [:]))
  }
  /// The store of the app itself, apart from any copy under another identifier.
  static let standard = TraceStore(
    directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Menagerie")
      .appendingPathComponent("traces"))

  var records: [Record] { state.withLock { $0.records } }
  func add(_ record: Record, trace: Trace) {
    let (records, dropped) = state.withLock { state in
      state.records.append(record)
      let mine = state.records.filter { $0.fleet == record.fleet && $0.machine == record.machine }
      let dropped = Set(
        mine.sorted { $0.start > $1.start }.dropFirst(Self.perMachine).map(\.id))
      state.records.removeAll { dropped.contains($0.id) }
      for id in dropped { state.traces[id] = nil }
      if directory == nil { state.traces[record.id] = trace }
      return (state.records, dropped)
    }
    guard let directory else { return }
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try? JSONEncoder().encode(trace).write(to: file(record.id, in: directory), options: .atomic)
    for id in dropped { try? FileManager.default.removeItem(at: file(id, in: directory)) }
    try? JSONEncoder().encode(records).write(
      to: directory.appendingPathComponent("index.json"), options: .atomic)
  }
  func trace(_ id: UUID) -> Trace? {
    if let kept = state.withLock({ $0.traces[id] }) { return kept }
    guard let directory, let data = try? Data(contentsOf: file(id, in: directory)) else {
      return nil
    }
    return try? JSONDecoder().decode(Trace.self, from: data)
  }
  private func file(_ id: UUID, in directory: URL) -> URL {
    directory.appendingPathComponent(id.uuidString.lowercased() + ".json")
  }
}
