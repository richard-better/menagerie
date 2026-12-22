import CryptoKit
import FleetKit
import Foundation
import ServiceManagement

/// The agent that ships in the app. launchd runs it as a login item, so it goes
/// on with the app closed.
public struct BundledAgent: Sendable {
  public enum State: Equatable, Sendable {
    case off, on
    /// Turned on here, but turned off in System Settings.
    case needsApproval
    /// Another agent has the port, such as Home Manager's.
    case elsewhere
  }
  let plist: String
  let label: String
  let program: URL
  /// Where it listens, always on loopback.
  public let port: UInt16

  /// Nil in a build without the agent, such as `swift run`.
  public init?(bundle: Bundle = .main) {
    let folder = bundle.bundleURL.appending(path: "Contents/Library/LaunchAgents")
    guard
      let file = try? FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: nil
      ).first(where: { $0.pathExtension == "plist" }),
      let data = try? Data(contentsOf: file)
    else { return nil }
    self.init(plist: file.lastPathComponent, data: data, app: bundle.bundleURL)
  }
  init?(plist: String, data: Data, app: URL) {
    struct Job: Decodable {
      enum CodingKeys: String, CodingKey {
        case label = "Label"
        case program = "BundleProgram"
        case arguments = "ProgramArguments"
      }
      let label, program: String
      let arguments: [String]
    }
    guard let job = try? PropertyListDecoder().decode(Job.self, from: data),
      let port = job.arguments.last?.split(separator: ":").last.flatMap({ UInt16($0) })
    else { return nil }
    self.plist = plist
    label = job.label
    program = app.appending(path: job.program)
    self.port = port
  }

  private var service: SMAppService { .agent(plistName: plist) }

  public func state() async -> State {
    switch service.status {
    case .enabled: .on
    case .requiresApproval: .needsApproval
    default: await answers() ? .elsewhere : .off
    }
  }
  /// Whether an agent answers on the port, whoever runs it.
  public func answers() async -> Bool {
    let session = URLSession(configuration: .ephemeral)
    defer { session.invalidateAndCancel() }
    return
      (try? await Poller.get("http://127.0.0.1:\(port)/status", session: session)) != nil
  }

  public func start() throws {
    do {
      try service.register()
    } catch {
      // macOS reports a login item it holds back as an error too.
      if service.status != .requiresApproval { throw error }
    }
    remember()
  }
  public func stop() async throws { try await service.unregister() }

  private static let runningKey = "bundledAgentRunning"
  private var digest: String? {
    (try? Data(contentsOf: program)).map {
      SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined()
    }
  }
  private func remember() { UserDefaults.standard.set(digest, forKey: Self.runningKey) }
  /// Registers the agent again if the app was replaced since, or it is on but
  /// does not answer. launchd runs the old one until it ends and then cannot
  /// find the new one: it holds on to the bundle it was given.
  public func refresh() async throws {
    guard service.status == .enabled else { return }
    if digest == UserDefaults.standard.string(forKey: Self.runningKey) {
      // At login both start at once.
      for _ in 0..<10 {
        if await answers() { return }
        try await Task.sleep(for: .milliseconds(500))
      }
    }
    try await stop()
    try start()
  }
}
