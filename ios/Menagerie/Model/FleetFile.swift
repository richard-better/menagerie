import FleetKit
import Foundation

/// Where the iPhone finds the fleet file: one picked in Files, such as the
/// Mac's in iCloud Drive, read again on every refresh so edits show up; the
/// copy of a paired Mac's; or `fleet.yaml` dropped into the app's own folder.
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
    return [PairedFleet.file, inDocuments].first {
      FileManager.default.fileExists(atPath: $0.path)
    }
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
      return try result.get()
    }.value
  }
}
