import Foundation
import Synchronization

/// Tailscale SSH in check mode sends a browser sign-in link as an SSH auth
/// banner, then holds the connection, for up to 30 minutes, until the sign-in
/// is approved; then the connection goes through. A connection is watched for
/// that prompt so the app can offer the link while it waits.
///
/// The link opens a sign-in that approves a connection, so only the
/// connection's own banner may supply it: ssh prints banners on standard
/// error, before authentication ends and so before the command on the machine
/// can print anything. Anything the command prints, such as a build's log,
/// could carry the same words with a link of its own, and is never read.
public final class SignInWatch: Sendable {
  private struct State {
    var tail = ""
    var url: URL?
    /// Whether the command has printed: past authentication, so no banner.
    var authenticated = false
  }
  private let state = Mutex(State())
  private let report: @Sendable (URL?) -> Void
  /// `report` hears the link when a prompt completes, and nil once the
  /// connection goes on.
  public init(report: @escaping @Sendable (URL?) -> Void = { _ in }) { self.report = report }
  /// The link of a prompt that nothing has followed yet: the connection is
  /// still waiting for the sign-in.
  public var url: URL? { state.withLock { $0.url } }
  /// The connection's standard error, where ssh prints the banner.
  public func standardError(_ data: Data) {
    let text = String(decoding: data, as: UTF8.self)
    let change: URL?? = state.withLock { state in
      guard !state.authenticated else { return .none }
      if state.url != nil {
        // Anything after the prompt means the connection went on.
        guard !text.allSatisfy(\.isWhitespace) else { return .none }
        state.authenticated = true
        state.url = nil
        return .some(nil)
      }
      state.tail = String((state.tail + text).suffix(4096))
      guard let url = Self.prompt(in: state.tail) else { return .none }
      state.tail = ""
      state.url = url
      return .some(url)
    }
    if let change { report(change) }
  }
  /// The connection's standard output: the command on the machine is running.
  public func standardOutput(_ data: Data) {
    guard !data.isEmpty else { return }
    let cleared = state.withLock { state in
      state.authenticated = true
      defer { state.url = nil }
      return state.url != nil
    }
    if cleared { report(nil) }
  }
  /// The connection has ended: whatever it waited for, it waits no more.
  public func finish() {
    let cleared = state.withLock { state in
      defer { state.url = nil }
      return state.url != nil
    }
    if cleared { report(nil) }
  }
  /// The link in Tailscale's prompt, both lines whole and in order, with
  /// nothing after them, and only a link to Tailscale's sign-in page.
  static func prompt(in text: String) -> URL? {
    guard
      let match = text.firstMatch(
        of:
          /(?m)^# Tailscale SSH requires an additional check\.\s*^# To authenticate, visit: (https:\/\/\S+)\s+\z/
      ),
      let url = URL(string: String(match.1)), url.scheme == "https",
      url.host == "login.tailscale.com", url.path.hasPrefix("/a/"), url.user == nil,
      url.port == nil
    else { return nil }
    return url
  }
}
