import FleetKit
import Foundation

/// Where the iPhone finds the fleet file: one picked in Files, such as the
/// Mac's in iCloud Drive, read again on every refresh so edits show up; or
/// `fleet.yaml` dropped into the app's own folder.
enum FleetFile {
  /// The app's folder in Files, which a Mac's Finder can also copy into.
  static var inDocuments: URL { URL.documentsDirectory.appending(path: "fleet.yaml") }
  private static let bookmarkKey = "fleetBookmark"

  /// The file to read, if there is one.
  static var location: URL? {
    if let data = UserDefaults.standard.data(forKey: bookmarkKey) {
      var stale = false
      if let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) {
        if stale, let fresh = try? url.bookmarkData() {
          UserDefaults.standard.set(fresh, forKey: bookmarkKey)
        }
        return url
      }
    }
    return FileManager.default.fileExists(atPath: inDocuments.path) ? inDocuments : nil
  }
  /// Remembers a file picked in Files.
  static func choose(_ url: URL) throws {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    UserDefaults.standard.set(try url.bookmarkData(), forKey: bookmarkKey)
  }
  static func forget() { UserDefaults.standard.removeObject(forKey: bookmarkKey) }

  /// Reads and parses the file, downloading it first if it lives in iCloud.
  nonisolated static func read(_ url: URL) async throws -> Fleet {
    try await Task.detached {
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      var failure: NSError?
      var result: Result<Fleet, any Error> = .failure(FleetError("Could not read the fleet file"))
      NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &failure) { url in
        result = Result {
          do {
            return try Fleet.load(path: url.path)
          } catch is Fleet.Missing {
            throw FleetError("The fleet file is gone from \(url.lastPathComponent)")
          }
        }
      }
      if let failure { throw FleetError(failure.localizedDescription) }
      return forPhone(try result.get())
    }.value
  }

  /// The fleet as the phone reaches it. The Mac that owns the file reaches its
  /// own agent and services on loopback; from the phone that Mac is the
  /// machine of that name on the tailnet.
  nonisolated static func forPhone(_ fleet: Fleet) -> Fleet {
    var fleet = fleet
    for (name, var machine) in fleet.machines where machine.ssh == nil {
      let reach = { (url: String?) in url.map { onTailnet($0, as: name) } }
      machine.agent = reach(machine.agent)
      machine.services = machine.services.map { service in
        var service = service
        service.url = onTailnet(service.url, as: name)
        service.health = reach(service.health)
        return service
      }
      fleet.machines[name] = machine
    }
    return fleet
  }
  nonisolated private static func onTailnet(_ url: String, as name: String) -> String {
    guard var parts = URLComponents(string: url), let host = parts.host?.lowercased(),
      host == "localhost" || host == "::1" || host == "[::1]" || host.hasPrefix("127.")
    else { return url }
    parts.host = name
    return parts.string ?? url
  }
}
