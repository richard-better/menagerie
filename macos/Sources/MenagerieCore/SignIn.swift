import Foundation
import Synchronization

/// Tailscale SSH in check mode prints a browser sign-in link, then holds the
/// connection, for up to 30 minutes, until the sign-in is approved; then the
/// connection goes through. A step's output is watched for that prompt so the
/// app can offer the link while the step waits.
public final class SignInWatch: Sendable {
  private let state = Mutex((tail: "", url: URL?.none))
  public init() {}
  /// The link of a prompt that nothing has followed yet: the connection is
  /// still waiting for the sign-in.
  public var url: URL? { state.withLock { $0.url } }
  /// Adds output; returns the sign-in link when it completes a prompt.
  @discardableResult public func scan(_ chunk: String) -> URL? {
    state.withLock { state in
      // Anything after the prompt means the connection went on.
      if state.url != nil {
        guard !chunk.allSatisfy(\.isWhitespace) else { return nil }
        state = ("", nil)
      }
      state.tail = String((state.tail + chunk).suffix(4096))
      // Only Tailscale's own prompt, both lines whole and in order, and only a
      // link to Tailscale's sign-in page: build output on the machine could
      // print the same words with a link of its own.
      guard
        let match = state.tail.firstMatch(
          of:
            /(?m)^# Tailscale SSH requires an additional check\.\s*^# To authenticate, visit: (https:\/\/\S+)\s/
        ),
        let url = URL(string: String(match.1)), url.scheme == "https",
        url.host == "login.tailscale.com", url.path.hasPrefix("/a/"), url.user == nil,
        url.port == nil
      else { return nil }
      // A later prompt is found afresh, not this one again; output after it in
      // the same chunk means the connection already went on.
      let rest = String(state.tail[match.range.upperBound...])
      guard rest.allSatisfy(\.isWhitespace) else {
        state = (rest, nil)
        return nil
      }
      state = ("", url)
      return url
    }
  }
}
