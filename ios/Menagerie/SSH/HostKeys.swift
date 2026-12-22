import FleetKit
import Foundation

/// The host keys machines showed the first time the app connected to them. A
/// machine that later shows another key is refused until its key is forgotten,
/// as OpenSSH does with `known_hosts`.
enum HostKeys {
  private static let key = "hostKeys"
  private static var stored: [String: String] {
    UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
  }
  /// Trusts `hostKey`, written as OpenSSH writes public keys, for `host` if it
  /// is the key `host` showed before or `host` is new. Throws if it differs.
  static func check(_ hostKey: String, for host: String, port: Int) throws {
    let name = port == 22 ? host : "[\(host)]:\(port)"
    guard let known = stored[name] else {
      var keys = stored
      keys[name] = hostKey
      UserDefaults.standard.set(keys, forKey: key)
      return
    }
    // A machine has a key of each kind, and may show any of them.
    guard known.split(separator: "\n").contains(Substring(hostKey)) else {
      throw FleetError(
        "\(host) shows a different host key than before. If it was reinstalled, forget its key "
          + "from the fleet menu; otherwise something else answers in its place.")
    }
  }
  /// Trusts the keys a paired Mac knows `host` by, in place of what it showed.
  static func trust(_ hostKeys: [String: [String]]) {
    var keys = stored
    for (host, known) in hostKeys { keys[host] = known.joined(separator: "\n") }
    UserDefaults.standard.set(keys, forKey: key)
  }
  /// Forgets every machine's key, to trust whatever each shows next.
  static func forgetAll() { UserDefaults.standard.removeObject(forKey: key) }
}
