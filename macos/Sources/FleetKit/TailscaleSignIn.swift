import Foundation

/// Tailscale SSH in check mode sends a browser sign-in link as an SSH auth
/// banner, then holds the connection, for up to 30 minutes, until the sign-in
/// is approved. Only a connection's own banner may supply the link: anything
/// a build prints could carry the same words with a link of its own.
public enum TailscaleSignIn {
  /// The link in Tailscale's prompt, both lines whole and in order, with
  /// nothing after them, and only a link to Tailscale's sign-in page.
  public static func link(in text: String) -> URL? {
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
