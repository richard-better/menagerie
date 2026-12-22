import Foundation
import Network

/// Where a machine shares its screen: its own address, on the port macOS and
/// VNC servers use, unless the fleet file says otherwise.
public struct ScreenAddress: Hashable, Sendable {
  public static let defaultPort: UInt16 = 5900
  public var host: String
  public var port: UInt16
  /// The account to offer when signing in.
  public var user: String?
  public init(host: String, port: UInt16 = defaultPort, user: String? = nil) {
    self.host = host
    self.port = port
    self.user = user
  }
  /// Nil for a phone, whose screen nothing can share.
  public init?(_ machine: Machine, name: String) {
    guard machine.device != .phone else { return nil }
    let ssh = machine.ssh.flatMap(Self.split)
    let agent = machine.agent.flatMap { URLComponents(string: $0)?.host }
      .flatMap { ["localhost", "127.0.0.1", "[::1]"].contains($0) ? nil : $0 }
    self.init(
      host: machine.screen?.host ?? ssh?.host ?? agent ?? name,
      port: machine.screen?.port ?? Self.defaultPort, user: machine.screen?.user ?? ssh?.user)
  }
  /// The user and host in `user@host` or `ssh://user@host:port`.
  private static func split(_ ssh: String) -> (user: String?, host: String)? {
    if ssh.hasPrefix("ssh://") {
      guard let url = URLComponents(string: ssh), let host = url.host, !host.isEmpty else {
        return nil
      }
      return (url.user, host)
    }
    guard let at = ssh.lastIndex(of: "@") else { return ssh.isEmpty ? nil : (nil, ssh) }
    let host = String(ssh[ssh.index(after: at)...])
    return host.isEmpty ? nil : (String(ssh[..<at]), host)
  }

  /// Whether a screen is shared there now: the server speaks first, and says
  /// which version of the protocol it knows.
  public func answers(within limit: Duration = .seconds(3)) async -> Bool {
    guard let port = NWEndpoint.Port(rawValue: port) else { return false }
    let connection = NWConnection(host: .init(host), port: port, using: .tcp)
    defer { connection.cancel() }
    return await withTaskGroup(of: Bool.self) { group in
      group.addTask {
        await withTaskCancellationHandler {
          await withCheckedContinuation { done in
            connection.receive(minimumIncompleteLength: 4, maximumLength: 12) { data, _, _, _ in
              done.resume(returning: data?.starts(with: Data("RFB ".utf8)) == true)
            }
            connection.start(queue: .global(qos: .utility))
          }
        } onCancel: {
          connection.cancel()
        }
      }
      group.addTask {
        try? await Task.sleep(for: limit)
        return false
      }
      defer { group.cancelAll() }
      return await group.next() ?? false
    }
  }
}
