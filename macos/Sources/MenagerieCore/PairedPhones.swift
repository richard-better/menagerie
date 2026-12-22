import FleetKit
import Foundation

/// An iPhone paired with this Mac. The agent reads the list too, to hand each
/// phone its fleet file (`crates/agent/src/fleet_copy.rs`).
public struct PairedPhone: Codable, Equatable, Sendable, Identifiable {
  public var id: String
  public var name: String
  /// The phone's Tailscale device, so pairing it again replaces it.
  public var device: String
  public var key: [UInt8]
  public var fleet: String
  public var paired: Date
  public init(name: String, device: String, fleet: String, paired: Date = Date()) {
    id = UUID().uuidString.lowercased()
    self.name = name
    self.device = device
    self.fleet = fleet
    self.paired = paired
    key = Sealed.newKey()
  }
}

/// The list of paired phones on disk, which only this account may read.
public struct PairedPhones: Sendable {
  public let path: String
  public init(path: String = PairedPhones.path) { self.path = path }
  public static var path: String {
    let state =
      ProcessInfo.processInfo.environment["XDG_STATE_HOME"].flatMap { $0.isEmpty ? nil : $0 }
      ?? NSHomeDirectory() + "/.local/state"
    return state + "/menagerie/phones.json"
  }
  private func all() throws -> [PairedPhone] {
    guard FileManager.default.fileExists(atPath: path) else { return [] }
    return try JSONDecoder().decode(
      [PairedPhone].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
  }
  /// The phones that follow the fleet file at `fleet`.
  public func list(fleet: String) throws -> [PairedPhone] {
    try all().filter { $0.fleet == fleet }
  }
  /// Adds `phone`, in place of the same device's earlier pairing.
  public func add(_ phone: PairedPhone) throws {
    try save(all().filter { $0.device != phone.device || $0.fleet != phone.fleet } + [phone])
  }
  public func remove(_ id: PairedPhone.ID) throws { try save(all().filter { $0.id != id }) }

  private func save(_ phones: [PairedPhone]) throws {
    let folder = (path as NSString).deletingLastPathComponent
    try FileManager.default.createDirectory(
      atPath: folder, withIntermediateDirectories: true)
    // Written aside with its permissions already set: it holds keys.
    let draft = folder + "/.phones-\(UUID().uuidString)"
    defer { try? FileManager.default.removeItem(atPath: draft) }
    guard
      FileManager.default.createFile(
        atPath: draft, contents: try JSONEncoder().encode(phones),
        attributes: [.posixPermissions: 0o600]), rename(draft, path) == 0
    else { throw FleetError("Could not write \(path)") }
  }
}
