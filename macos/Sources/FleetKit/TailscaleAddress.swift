import Network

public enum TailscaleAddress {
  /// Whether `text` is an address from the ranges Tailscale gives its devices.
  public static func isValid(_ text: String) -> Bool {
    if let ip = IPv4Address(text) {
      return ip.rawValue[0] == 100 && (64...127).contains(ip.rawValue[1])
    }
    return IPv6Address(text)?.rawValue.starts(with: [0xfd, 0x7a, 0x11, 0x5c, 0xa1, 0xe0]) == true
  }
}
