import Foundation
import Synchronization

/// Tailscale SSH in check mode asks for a browser sign-in now and then, and
/// waits for it. A sync cannot sign in, so it stops and hands over the link.
public struct SignInRequired: Error, CustomStringConvertible, Sendable {
  public let url: URL
  public init(url: URL) { self.url = url }
  public var description: String { "Tailscale needs you to sign in before Menagerie can connect" }
}
/// Watches a step's output for Tailscale's sign-in prompt, which ends with the
/// line "# To authenticate, visit: https://login.tailscale.com/a/…".
final class SignInWatch: Sendable {
  private let state = Mutex((tail: "", url: URL?.none))
  var url: URL? { state.withLock { $0.url } }
  /// Adds output; returns the sign-in link once the whole prompt has arrived.
  func scan(_ chunk: String) -> URL? {
    state.withLock { state in
      if let url = state.url { return url }
      state.tail = String((state.tail + chunk).suffix(4096))
      guard state.tail.contains("Tailscale SSH requires an additional check"),
        let match = state.tail.firstMatch(of: /To authenticate, visit:\s*(https:\/\/\S+)\s/),
        let url = URL(string: String(match.1))
      else { return nil }
      state.url = url
      return url
    }
  }
}
