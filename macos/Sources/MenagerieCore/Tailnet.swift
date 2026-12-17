import Foundation
import Network

/// The local client's view of other devices. Discovery never contacts a peer.
public struct Tailnet: Sendable {
  public struct Peer: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let dns: String
    public let os: String
    public let address: String
    public let online: Bool

    public func shell(user: String) -> Command? {
      guard online, user.isEmpty || Machine.validSSHUser(user) else { return nil }
      let login = user.isEmpty ? [] : ["-l", user]
      return Command("/usr/bin/ssh", ["-tt"] + login + ["--", address])
    }
  }

  public static let executable = [
    "/usr/local/bin/tailscale", "/opt/homebrew/bin/tailscale",
    "/run/current-system/sw/bin/tailscale", "/Applications/Tailscale.app/Contents/MacOS/Tailscale",
  ].first(where: FileManager.default.isExecutableFile(atPath:))

  public let peers: [Peer]

  public static func read() throws -> Self {
    guard let executable else { throw FleetError("Install Tailscale on this Mac.") }
    let result = try Runner.run(Command(executable, ["status", "--json"], timeout: 5))
    guard result.status == 0 else { throw FleetError("Open Tailscale and check your connection.") }
    return try Self(data: Data(result.output.utf8))
  }

  init(data: Data) throws {
    struct Status: Decodable {
      struct Node: Decodable {
        enum CodingKeys: String, CodingKey {
          case id = "ID"
          case hostName = "HostName"
          case dnsName = "DNSName"
          case os = "OS"
          case online = "Online"
          case tailscaleIPs = "TailscaleIPs"
        }
        let id, hostName, dnsName, os: String?
        let online: Bool?
        let tailscaleIPs: [String]?
      }
      enum CodingKeys: String, CodingKey {
        case backendState = "BackendState"
        case peer = "Peer"
      }
      let backendState: String
      let peer: [String: Node]?
    }
    let status = try JSONDecoder().decode(Status.self, from: data)
    guard status.backendState == "Running" else {
      throw FleetError("Connect this Mac to Tailscale to see your devices.")
    }
    peers = (status.peer ?? [:]).compactMap { key, node -> Peer? in
      let addresses = node.tailscaleIPs ?? []
      // Never pass a peer-controlled host name to SSH.
      guard
        let address = addresses.first(where: { value in
          guard let ip = IPv4Address(value) else { return false }
          return ip.rawValue[0] == 100 && (64...127).contains(ip.rawValue[1])
        })
          ?? addresses.first(where: { value in
            IPv6Address(value)?.rawValue.starts(with: [0xfd, 0x7a, 0x11, 0x5c, 0xa1, 0xe0]) == true
          })
      else { return nil }
      let dns = (node.dnsName ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "."))
      let host = node.hostName ?? ""
      let name = dns.split(separator: ".").first.map(String.init) ?? (host.isEmpty ? address : host)
      return Peer(
        id: node.id ?? key, name: name, dns: dns, os: node.os ?? "", address: address,
        online: node.online == true)
    }.sorted {
      if $0.online != $1.online { return $0.online }
      return $0.name.localizedStandardCompare($1.name) == .orderedAscending
    }
  }
}
