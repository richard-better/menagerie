import FleetKit
import Foundation
import Security

/// The fleet of the Mac this iPhone is paired with: a copy of its fleet file in
/// the app's private folder, and the pairing itself in the keychain, since it
/// holds a key.
enum PairedFleet {
  static var file: URL { URL.applicationSupportDirectory.appending(path: "paired-fleet.yaml") }
  private static var query: [CFString: Any] {
    [
      kSecClass: kSecClassGenericPassword,
      kSecAttrService: "me.richardb.menagerie.pairing",
      kSecAttrAccount: "mac",
    ]
  }

  /// The pairing, if there is one. The keychain outlives a deleted app, but the
  /// copy does not, and one without the other is no pairing.
  static var pairing: Pairing? {
    guard FileManager.default.fileExists(atPath: file.path) else { return nil }
    var query = query
    query[kSecReturnData] = true
    var item: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
      let data = item as? Data
    else { return nil }
    return try? JSONDecoder().decode(Pairing.self, from: data)
  }
  static func save(_ pairing: Pairing, fleet: String) throws {
    _ = try Fleet.parse(fleet)
    let data = try JSONEncoder().encode(pairing)
    SecItemDelete(query as CFDictionary)
    var item = query
    item[kSecValueData] = data
    item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else {
      throw FleetError("Could not keep the pairing in this iPhone’s keychain.")
    }
    try write(fleet)
  }
  static func forget() {
    SecItemDelete(query as CFDictionary)
    try? FileManager.default.removeItem(at: file)
  }
  nonisolated static func write(_ fleet: String) throws {
    let folder = URL.applicationSupportDirectory
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(fleet.utf8).write(to: folder.appending(path: "paired-fleet.yaml"), options: .atomic)
  }
}

/// Follows the paired Mac's fleet file while the app is in view. A Mac that is
/// asleep, or whose agent is too old to answer, leaves the copy as it was.
@MainActor final class FleetFollower {
  let pairing: Pairing
  private var asked: ContinuousClock.Instant?
  init(_ pairing: Pairing) { self.pairing = pairing }
  /// Asks for the file unless it did in the last half minute. The next reading
  /// of the copy finds what changed.
  func follow() {
    guard asked.map({ ContinuousClock.now - $0 > .seconds(30) }) ?? true else { return }
    asked = .now
    let pairing = pairing
    Task {
      guard let text = try? await pairing.fetchFleet(), (try? Fleet.parse(text)) != nil,
        // Paired anew or forgotten meanwhile: this is no longer its copy.
        PairedFleet.pairing == pairing,
        text != (try? String(contentsOf: PairedFleet.file, encoding: .utf8))
      else { return }
      try? PairedFleet.write(text)
    }
  }
}
