import Darwin
import FleetKit
import Foundation

/// This iPhone's own addresses on the tailnet, which say which of a choice's
/// subjects it is. Only a tunnel's count: a mobile network can give a phone an
/// address from the same range.
enum TailnetInterface {
  static func addresses() -> [String] {
    var first: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&first) == 0 else { return [] }
    defer { freeifaddrs(first) }
    return sequence(first: first, next: { $0?.pointee.ifa_next }).compactMap { entry in
      guard let entry = entry?.pointee, let address = entry.ifa_addr,
        String(cString: entry.ifa_name).hasPrefix("utun")
      else { return nil }
      var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
      guard
        getnameinfo(
          address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0,
          NI_NUMERICHOST) == 0
      else { return nil }
      let text = String(
        decoding: host.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
      return TailscaleAddress.isValid(text) ? text : nil
    }
  }
}
