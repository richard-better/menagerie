import Foundation
import MenagerieCore
import Synchronization

/// The rebuilds running on other machines, kept on disk so the app finds them
/// again after it restarts. Written from the worker that starts a rebuild,
/// before the rebuild starts.
final class JobStore: Sendable {
  struct Record: Codable, Equatable, Sendable {
    /// The fleet file the machine is named in.
    var fleet: String
    var machine: String
    var action: Deployment.Action
    var job: RemoteJob
    /// The generation the machine ran as the rebuild started.
    var generationBefore: UInt64?
  }
  private let url: URL?
  private let records: Mutex<[Record]>
  /// Reads the records at `url`; with none, they live only as long as the store.
  init(url: URL? = nil) {
    self.url = url
    let saved = url.flatMap { try? Data(contentsOf: $0) }.flatMap {
      try? JSONDecoder().decode([Record].self, from: $0)
    }
    records = Mutex(saved ?? [])
  }
  /// The store of the app itself, apart from any copy under another identifier.
  static let standard = JobStore(
    url: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Menagerie")
      .appendingPathComponent("jobs.json"))
  func add(_ record: Record) {
    records.withLock {
      $0.removeAll { $0.job == record.job }
      $0.append(record)
      save($0)
    }
  }
  func remove(_ job: RemoteJob) {
    records.withLock {
      $0.removeAll { $0.job == job }
      save($0)
    }
  }
  func records(fleet: String) -> [Record] { records.withLock { $0.filter { $0.fleet == fleet } } }
  private func save(_ records: [Record]) {
    guard let url else { return }
    try? FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? JSONEncoder().encode(records).write(to: url, options: .atomic)
  }
}
