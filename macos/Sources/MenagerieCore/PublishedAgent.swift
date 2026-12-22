import FleetKit
import Foundation
import Synchronization

/// The agent's port on the tailnet, which `tailscale serve` publishes until it
/// is told to stop. Tailscale says who is asking, and the agent decides what
/// they may read.
public struct PublishedAgent: Sendable {
  public enum State: Equatable, Sendable {
    case off, on
    /// The port publishes something else, which is not ours to replace.
    case taken
  }
  public let port: UInt16
  public init(port: UInt16) { self.port = port }

  public func state() throws -> State {
    let result = try Self.tailscale(["serve", "status", "--json"])
    return try state(from: Data(result.checked().utf8))
  }
  func state(from json: Data) throws -> State {
    struct Status: Decodable {
      struct Port: Decodable {}
      struct Site: Decodable {
        struct Handler: Decodable {
          enum CodingKeys: String, CodingKey { case proxy = "Proxy" }
          let proxy: String?
        }
        enum CodingKeys: String, CodingKey { case handlers = "Handlers" }
        let handlers: [String: Handler]?
      }
      enum CodingKeys: String, CodingKey {
        case ports = "TCP"
        case sites = "Web"
      }
      let ports: [String: Port]?
      let sites: [String: Site]?
    }
    let status = try JSONDecoder().decode(Status.self, from: json)
    guard status.ports?[String(port)] != nil else { return .off }
    let sites = (status.sites ?? [:]).filter { $0.key.hasSuffix(":\(port)") }.values
    let ours = sites.contains { site in
      guard let proxy = site.handlers?["/"]?.proxy, let url = URLComponents(string: proxy) else {
        return false
      }
      return url.port == Int(port) && ["127.0.0.1", "localhost"].contains(url.host)
    }
    return ours ? .on : .taken
  }

  public func start() throws {
    switch try state() {
    case .on: return
    case .taken:
      throw FleetError(
        "Tailscale already publishes something else on port \(port) of this Mac.")
    case .off:
      try change(["--bg", "--http", String(port), "http://127.0.0.1:\(port)"])
    }
  }
  public func stop() throws {
    guard try state() == .on else { return }
    try change(["--http", String(port), "off"])
  }
  private func change(_ arguments: [String]) throws {
    // On a tailnet without Serve, Tailscale prints where to allow it and waits.
    let said = Mutex("")
    do {
      _ = try Self.tailscale(["serve"] + arguments) { text in said.withLock { $0 += text } }
        .checked()
    } catch {
      let text = said.withLock { $0 }.trimmingCharacters(in: .whitespacesAndNewlines)
      throw text.isEmpty ? error : FleetError(text)
    }
  }
  private static func tailscale(
    _ arguments: [String], output: @Sendable (String) -> Void = { _ in }
  ) throws -> CommandResult {
    guard let executable = Tailnet.executable else {
      throw FleetError("Install Tailscale on this Mac.")
    }
    return try Runner.run(Command(executable, arguments, timeout: 10), output: output)
  }
}
