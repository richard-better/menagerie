import FleetKit
import Foundation

/// The rebuilds the app has started and not seen end, kept across launches:
/// a rebuild outlives the app, and the next launch follows it again.
enum JobRecords {
  struct Record: Codable, Equatable {
    var machine: String
    var job: RemoteJob
    var action: RebuildAction
  }
  private static let key = "runningJobs"
  static var all: [Record] {
    guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
    return (try? JSONDecoder().decode([Record].self, from: data)) ?? []
  }
  static func save(_ record: Record) {
    write(all.filter { $0.machine != record.machine } + [record])
  }
  static func remove(machine: String) { write(all.filter { $0.machine != machine }) }
  private static func write(_ records: [Record]) {
    UserDefaults.standard.set(try? JSONEncoder().encode(records), forKey: key)
  }
}
