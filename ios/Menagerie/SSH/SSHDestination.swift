import FleetKit
import Foundation

/// Where a fleet file's `ssh:` points: `user@host` or `ssh://user@host:port`.
/// The iPhone has no SSH config to look a user or an alias up in, so the user
/// has to be named and the host has to resolve on the tailnet.
struct SSHDestination: Sendable, Hashable {
  var user: String
  var host: String
  var port: Int = 22

  init(user: String, host: String, port: Int = 22) {
    self.user = user
    self.host = host
    self.port = port
  }
  init(_ text: String) throws {
    if text.hasPrefix("ssh://") {
      guard let url = URLComponents(string: text), let user = url.user, let host = url.host,
        !user.isEmpty, !host.isEmpty
      else { throw FleetError("\(text) names no user. Write it as ssh://user@host.") }
      self.init(user: user, host: host, port: url.port ?? 22)
      return
    }
    guard let at = text.lastIndex(of: "@"), at != text.startIndex else {
      throw FleetError("\(text) names no user. Write it as user@host.")
    }
    let host = String(text[text.index(after: at)...])
    guard !host.isEmpty, !host.contains(":"), !host.contains("/") else {
      throw FleetError("\(text) is not a user@host the iPhone can reach.")
    }
    self.init(user: String(text[..<at]), host: host)
  }
}
