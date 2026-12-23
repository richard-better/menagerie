import Foundation
import Yams

public struct FleetError: Error, CustomStringConvertible, Sendable {
  public let description: String
  /// The HTTP status of a response outside 2xx.
  public var status: Int?
  public init(_ description: String, status: Int? = nil) {
    self.description = description
    self.status = status
  }
}

public struct Service: Decodable, Equatable, Sendable {
  public var name: String
  public var icon: String?
  public var url: String
  public var health: String?
}
public struct SyncConfiguration: Decodable, Equatable, Sendable {
  /// The name of the plugin that syncs the machine, or `custom` for a command.
  public struct Preset: RawRepresentable, Hashable, Decodable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let nixDarwin = Preset(rawValue: "nix-darwin")
    public static let nixos = Preset(rawValue: "nixos")
    public static let homeManager = Preset(rawValue: "home-manager")
    public static let custom = Preset(rawValue: "custom")
    /// Those whose generations and configuration Nix can read.
    public static let nix: [Preset] = [.nixDarwin, .nixos, .homeManager]
    public var isNix: Bool { Self.nix.contains(self) }
  }
  public var preset: Preset
  public var repo: String?
  public var command: String?
  public var flake: String?
}
/// Where a machine's screen is shared, when it is not the usual port on the
/// machine itself.
public struct ScreenConfiguration: Decodable, Equatable, Sendable {
  public var host: String?
  public var port: UInt16?
  /// The account to offer when signing in.
  public var user: String?
}
public struct Machine: Decodable, Equatable, Sendable {
  public enum Device: String, Decodable, Sendable {
    case laptop, desktop, server, box, phone, other
    case linuxLaptop = "linux-laptop"
    case raspberryPi = "raspberry-pi"
  }
  public var role: String?
  public var device: Device = .other
  public var tailscale: String?
  public var agent: String?
  public var ssh: String?
  public var sshUsers: [String]
  public static func validSSHUser(_ user: String) -> Bool {
    user.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_.-]*/) != nil
  }
  public var sync: SyncConfiguration?
  public var screen: ScreenConfiguration?
  public var services: [Service] = []
  enum CodingKeys: String, CodingKey {
    case role, device, tailscale, agent, ssh, sync, screen, services
    case sshUsers = "ssh_users"
  }
  public init(from decoder: any Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    role = try c.decodeIfPresent(String.self, forKey: .role)
    device = try c.decodeIfPresent(Device.self, forKey: .device) ?? .other
    tailscale = try c.decodeIfPresent(String.self, forKey: .tailscale)
    agent = try c.decodeIfPresent(String.self, forKey: .agent)
    ssh = try c.decodeIfPresent(String.self, forKey: .ssh)
    sshUsers = try c.decodeIfPresent([String].self, forKey: .sshUsers) ?? []
    guard sshUsers.isEmpty || (ssh != nil && sshUsers.allSatisfy(Self.validSSHUser)) else {
      throw FleetError("ssh_users requires an SSH destination and valid login names")
    }
    sync = try c.decodeIfPresent(SyncConfiguration.self, forKey: .sync)
    screen = try c.decodeIfPresent(ScreenConfiguration.self, forKey: .screen)
    services = try c.decodeIfPresent([Service].self, forKey: .services) ?? []
  }
}
public struct Fleet: Sendable, Equatable {
  public var repo: String?
  public var branch: String
  public var commitMessage: String?
  public var machines: [String: Machine]
  public var order: [String]
  public var repoPath: String? { repo.map(expandHome) }
  /// A fleet of no machines, before a fleet file is read.
  public static let empty = Fleet(
    repo: nil, branch: "main", commitMessage: nil, machines: [:], order: [])

  public static func parse(_ text: String) throws -> Fleet {
    guard let root = try compose(yaml: text), let mapping = root.mapping else {
      throw FleetError("Fleet must be a mapping")
    }
    try check(root, keys: ["version", "repo", "branch", "commit_message", "machines"])
    struct Document: Decodable {
      enum CodingKeys: String, CodingKey {
        case version, repo, branch, machines
        case commitMessage = "commit_message"
      }
      var version: Int
      var repo: String?
      var branch: String?
      var commitMessage: String?
      var machines: [String: Machine]?
    }
    let doc = try YAMLDecoder().decode(Document.self, from: text)
    guard doc.version == 1 else { throw FleetError("Unsupported fleet version \(doc.version)") }
    var order: [String] = []
    if let nodes = mapping["machines"]?.mapping {
      for (key, value) in nodes {
        guard let name = key.string else { throw FleetError("Machine name must be text") }
        guard !order.contains(name) else { throw FleetError("Duplicate machine \(name)") }
        order.append(name)
        try check(
          value,
          keys: [
            "role", "device", "tailscale", "agent", "ssh", "ssh_users", "sync", "screen",
            "services",
          ])
        if let screen = value.mapping?["screen"], screen.mapping != nil {
          try check(screen, keys: ["host", "port", "user"])
        }
        if let sync = value.mapping?["sync"], sync.mapping != nil {
          try check(sync, keys: ["preset", "repo", "command", "flake"])
        }
        for service in value.mapping?["services"]?.sequence ?? [] {
          try check(service, keys: ["name", "icon", "url", "health"])
        }
      }
    }
    for (name, machine) in doc.machines ?? [:] {
      if let sync = machine.sync {
        guard sync.preset.rawValue.wholeMatch(of: /[a-z0-9-]{1,40}/) != nil else {
          throw FleetError("\(name): sync preset must be a plugin's name")
        }
        guard (sync.preset == .custom) == (sync.command != nil) else {
          throw FleetError("\(name): only custom sync requires a command")
        }
      }
      guard
        machine.services.allSatisfy({
          !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        })
      else { throw FleetError("\(name): empty service name") }
    }
    return Fleet(
      repo: doc.repo, branch: doc.branch ?? "main", commitMessage: doc.commitMessage,
      machines: doc.machines ?? [:], order: order)
  }
  private static func check(_ node: Node, keys: Set<String>) throws {
    guard let mapping = node.mapping else { throw FleetError("Expected mapping") }
    var seen: Set<String> = []
    for (node, _) in mapping {
      let line = node.mark.map { " on line \($0.line)" } ?? ""
      guard let key = node.string, keys.contains(key) else {
        throw FleetError("Unknown field \(node.string ?? "that is not text")" + line)
      }
      guard seen.insert(key).inserted else { throw FleetError("Duplicate field \(key)" + line) }
    }
  }
  /// The fleet file is not there to read.
  public struct Missing: Error, Equatable, Sendable {}
  /// Reads the fleet file at `path`. A file that is not there throws `Missing`;
  /// any other failure throws a `FleetError` that says what to fix.
  public static func load(path: String) throws -> Fleet {
    guard FileManager.default.fileExists(atPath: path) else { throw Missing() }
    do {
      return try parse(String(contentsOfFile: path, encoding: .utf8))
    } catch let error as FleetError {
      throw error
    } catch let error as DecodingError {
      throw FleetError(describe(error))
    } catch let error as YamlError {
      throw FleetError(String(describing: error))
    } catch {
      throw FleetError(error.localizedDescription)
    }
  }
  private static func describe(_ error: DecodingError) -> String {
    let location = { (path: [any CodingKey]) in
      path.isEmpty ? "" : " at " + path.map(\.stringValue).joined(separator: ".")
    }
    switch error {
    case .keyNotFound(let key, let context):
      return "Missing field \(key.stringValue)" + location(context.codingPath)
    case .typeMismatch(_, let context), .valueNotFound(_, let context),
      .dataCorrupted(let context):
      return context.debugDescription + location(context.codingPath)
    @unknown default: return error.localizedDescription
    }
  }
  /// A first fleet file: this Mac alone, with what else a fleet holds as comments.
  public static func starter(hostname: String) -> String {
    let plain = hostname.wholeMatch(of: /[A-Za-z][A-Za-z0-9-]*/) != nil
    let name = plain ? hostname : "'" + hostname.replacingOccurrences(of: "'", with: "''") + "'"
    return """
      # Menagerie's fleet file. The app reads it again whenever you save it.
      # The README describes every field and how to install the agent:
      # https://github.com/richard-better/menagerie#readme
      version: 1
      # Your checkout of the configuration repo. Machines are compared with its
      # origin/<branch> to show how far behind they are.
      # repo: ~/path/to/your/config
      # branch: main
      machines:
        \(name):
          role: Workstation
          device: laptop # or linux-laptop, desktop, server, box, raspberry-pi, phone
          # The Mac the app runs on reaches its own agent locally.
          agent: http://localhost:9184
          # sync: { preset: nix-darwin, repo: ~/path/to/your/config }

        # A machine reached over SSH:
        # my-server:
        #   role: Server
        #   device: server
        #   agent: http://my-server:9184
        #   ssh: me@my-server
        #   sync: { preset: nixos, repo: ~/path/to/your/config }
        #   services:
        #     - { name: Jellyfin, icon: jellyfin, url: "http://my-server:8096", health: "http://my-server:8096/health" }

      """
  }
  /// The fleet of a Mac with no fleet file: itself, as a first file would have it.
  public static func only(hostname: String) -> Fleet {
    (try? parse(starter(hostname: hostname))) ?? .empty
  }
  public static var path: String {
    let env = ProcessInfo.processInfo.environment
    if let path = env["MENAGERIE_FLEET"], !path.isEmpty { return path }
    let config =
      env["XDG_CONFIG_HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? NSHomeDirectory() + "/.config"
    return config + "/menagerie/fleet.yaml"
  }
}
public func expandHome(_ path: String) -> String {
  if path == "~" { return NSHomeDirectory() }
  if path.hasPrefix("~/") { return NSHomeDirectory() + String(path.dropFirst()) }
  return path
}
