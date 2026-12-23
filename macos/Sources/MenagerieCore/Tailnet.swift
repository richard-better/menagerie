import Foundation

/// The local client's view of other devices. Discovery never contacts a peer.
public struct Tailnet: Sendable {
  public struct Owner: Hashable, Sendable {
    public let id: Int64
    public let name: String
    public let photo: URL?
  }

  public enum Ownership: Hashable, Sendable {
    case mine, tagged
    case person(Owner)
    case unknown
  }

  public struct Peer: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let dns: String
    public let os: String
    public let address: String
    public let online: Bool
    public let ownership: Ownership
    public let tags: [String]
    /// The SSH host keys of a device that runs Tailscale SSH, as it told
    /// Tailscale.
    public let sshHostKeys: [String]
    let addresses: [String]

    public var device: Machine.Device {
      switch os.lowercased() {
      case "ios", "android": .phone
      case "macos", "windows": .desktop
      case "linux": .server
      case "tvos": .box
      default: .other
      }
    }

    public func configuredName(in fleet: Fleet?) -> String? {
      guard let fleet else { return nil }
      if let exact = fleet.order.first(where: { fleet.machines[$0]?.tailscale == id }) {
        return exact
      }
      let hosts = Set((addresses + [dns, name]).filter { !$0.isEmpty }.map { $0.lowercased() })
      return fleet.order.first { key in
        guard let machine = fleet.machines[key], machine.tailscale == nil,
          !Deployment.isLocal(key, machine)
        else { return false }
        let ssh = machine.ssh?.split(separator: "@").last.map(String.init)
        let agent = machine.agent.flatMap { URL(string: $0)?.host }
        return [ssh, agent].compactMap { $0 }.contains {
          hosts.contains($0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[].")))
        }
      }
    }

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
  /// This Mac.
  public let me: Peer?
  /// The device a connection from `address` came from, which for an iPhone in
  /// the Simulator is this Mac.
  public func peer(at address: String) -> Peer? {
    (peers + [me].compactMap(\.self)).first { $0.addresses.contains(address) }
  }

  /// The app's own binary is its command line only when told so: without a
  /// shell's variables, as from the Dock, it would try to open its window.
  static var environment: [String: String] {
    ProcessInfo.processInfo.environment.merging(["TAILSCALE_BE_CLI": "1"]) { $1 }
  }
  static func command(_ arguments: [String], timeout: TimeInterval) throws -> Command {
    guard let executable else { throw FleetError("Install Tailscale on this Mac.") }
    var command = Command(executable, arguments, timeout: timeout)
    command.environment = environment
    return command
  }

  public static func read() throws -> Self {
    let result = try Runner.run(command(["status", "--json"], timeout: 5))
    guard result.status == 0 else { throw FleetError("Open Tailscale and check your connection.") }
    return try Self(data: Data(result.output.utf8))
  }

  init(data: Data) throws {
    struct Status: Decodable {
      struct Node: Decodable {
        enum CodingKeys: String, CodingKey {
          case userID = "UserID"
          case tags = "Tags"
          case id = "ID"
          case hostName = "HostName"
          case dnsName = "DNSName"
          case os = "OS"
          case online = "Online"
          case tailscaleIPs = "TailscaleIPs"
          case sshHostKeys
        }
        let userID: Int64?
        let tags: [String]?
        let id, hostName, dnsName, os: String?
        let online: Bool?
        let tailscaleIPs: [String]?
        let sshHostKeys: [String]?
      }
      struct Profile: Decodable {
        enum CodingKeys: String, CodingKey {
          case display = "DisplayName"
          case login = "LoginName"
          case photo = "ProfilePicURL"
        }
        let display, login, photo: String?
      }
      let local: Node?
      let users: [String: Profile]?
      enum CodingKeys: String, CodingKey {
        case local = "Self"
        case users = "User"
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
    func ownership(_ node: Status.Node) -> Ownership {
      if node.tags?.isEmpty == false { return .tagged }
      guard let id = node.userID, id > 0 else { return .unknown }
      if id == status.local?.userID, status.local?.tags?.isEmpty != false { return .mine }
      let profile = status.users?[String(id)]
      let name = [profile?.display, profile?.login].compactMap { $0 }.first { !$0.isEmpty }
      let photo = profile?.photo.flatMap { URL(string: $0) }
      let trusted =
        photo?.scheme == "https"
        && ["lh3.googleusercontent.com", "avatars.githubusercontent.com"].contains(photo?.host)
      return .person(Owner(id: id, name: name ?? "Unknown owner", photo: trusted ? photo : nil))
    }
    func peer(_ key: String, _ node: Status.Node) -> Peer? {
      let addresses = node.tailscaleIPs ?? []
      // Never pass a peer-controlled host name to SSH.
      let valid = addresses.filter(TailscaleAddress.isValid)
      guard let address = valid.first(where: { !$0.contains(":") }) ?? valid.first
      else { return nil }
      let dns = (node.dnsName ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "."))
      let host = node.hostName ?? ""
      let name = dns.split(separator: ".").first.map(String.init) ?? (host.isEmpty ? address : host)
      return Peer(
        id: node.id ?? key, name: name, dns: dns, os: node.os ?? "", address: address,
        online: node.online == true, ownership: ownership(node), tags: node.tags ?? [],
        sshHostKeys: node.sshHostKeys ?? [], addresses: addresses)
    }
    me = status.local.flatMap { peer("self", $0) }
    peers = (status.peer ?? [:]).compactMap(peer).sorted {
      // A status refresh must not move an Add button under the pointer.
      let order = $0.name.localizedStandardCompare($1.name)
      return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
    }
  }
}
