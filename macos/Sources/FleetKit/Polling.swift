import Foundation

public struct Checkout: Sendable {
  public var counts: Counts
  public var dirty: Bool
  public init(counts: Counts, dirty: Bool) {
    self.counts = counts
    self.dirty = dirty
  }
}
public struct PollResult: Sendable {
  public init() {}
  public var observations: [String: LiveReport] = [:]
  public var health: [String: String] = [:]
  public var drift: [String: Counts] = [:]
  public var driftErrors: [String: String] = [:]
  public var changes: [String: String] = [:]
  public var checkout: Checkout?
  public var history: GitHistory?
  /// Why the history could not be read, such as a `repo:` that is no checkout.
  public var historyError: String?
}
public enum Poller {
  private enum Response: Sendable {
    case agent(String, LiveReport)
    case service(String, String)
  }
  package static func get(
    _ url: String, method: String = "GET", headers: [String: String] = [:],
    limit: Int = 2 * 1024 * 1024, session: URLSession
  ) async throws -> (Data, HTTPURLResponse) {
    guard let url = URL(string: url) else { throw FleetError("Invalid URL") }
    var request = URLRequest(
      url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3)
    request.httpMethod = method
    for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
    // Incremental reads bound untrusted agent responses before decoding.
    let (bytes, response) = try await session.bytes(for: request)
    defer { bytes.task.cancel() }
    guard let response = response as? HTTPURLResponse else {
      throw FleetError("HTTP request failed")
    }
    guard (200..<300).contains(response.statusCode) else {
      throw FleetError("HTTP request failed", status: response.statusCode)
    }
    var data = Data()
    for try await byte in bytes {
      guard data.count < limit else { throw FleetError("Agent response exceeds limit") }
      data.append(byte)
    }
    return (data, response)
  }
  private static func agent(
    _ url: String, limit: Int = 2 * 1024 * 1024, session: URLSession, deadline: Duration
  ) async throws -> Data {
    try await withThrowingTaskGroup(of: Data.self) { group in
      group.addTask { try await get(url, limit: limit, session: session).0 }
      group.addTask {
        try await Task.sleep(for: deadline)
        throw FleetError("Agent request exceeded total deadline")
      }
      defer { group.cancelAll() }
      return try await group.next()!
    }
  }
  /// The machine's custom readings. An agent that has none to give, because it
  /// is older or this device is not its owner's, is no error.
  private static func readings(_ agent: String, session: URLSession, deadline: Duration) async
    -> CustomReadings?
  {
    guard
      let data = try? await Self.agent(
        agent + "/readings", limit: CustomReadings.byteLimit, session: session, deadline: deadline)
    else { return nil }
    return try? CustomReadings.decode(data)
  }
  private static func health(_ url: String, session: URLSession, deadline: Duration) async throws {
    try await withThrowingTaskGroup(of: Void.self) { group in
      group.addTask { try await healthHeaders(url, session: session) }
      group.addTask {
        try await Task.sleep(for: deadline)
        throw FleetError("Service request exceeded total deadline")
      }
      defer { group.cancelAll() }
      try await group.next()!
    }
  }
  private static func healthHeaders(_ url: String, session: URLSession) async throws {
    guard let url = URL(string: url) else { throw FleetError("Invalid URL") }
    let (bytes, response) = try await session.bytes(
      for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3))
    defer { bytes.task.cancel() }
    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode)
    else { throw FleetError("HTTP request failed") }
  }

  public static func poll(
    _ fleet: Fleet, known: [String: LiveReport], session: URLSession = .shared,
    agentDeadline: Duration = .seconds(3), healthDeadline: Duration = .seconds(3),
    onHealth: @Sendable ([String: String]) async -> Void = { _ in },
    comparison: @Sendable (Fleet, [String: LiveReport], [String: LiveReport]) async -> PollResult =
      { _, _, _ in PollResult() }
  ) async -> PollResult {
    var result = PollResult()
    await withTaskGroup(of: Response.self) { group in
      for (name, machine) in fleet.machines {
        if let agent = machine.agent {
          group.addTask {
            let base = agent.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            do {
              async let readings = Self.readings(base, session: session, deadline: agentDeadline)
              let data = try await Self.agent(
                base + "/status", session: session, deadline: agentDeadline)
              let report = try JSONDecoder().decode(AgentStatus.self, from: data)
              let received = Date()
              return .agent(
                name, LiveReport(report: report, received: received, readings: await readings))
            } catch {
              return .agent(
                name,
                LiveReport(error: (error as? FleetError)?.description ?? error.localizedDescription)
              )
            }
          }
        }
        for (index, service) in machine.services.enumerated() {
          if let url = service.health {
            group.addTask {
              let start = Date()
              do {
                try await Self.health(url, session: session, deadline: healthDeadline)
                return .service(
                  "\(name)/\(index)", "up · \(Int(Date().timeIntervalSince(start) * 1000)) ms")
              } catch {
                return .service(
                  "\(name)/\(index)",
                  "down · \((error as? FleetError)?.description ?? error.localizedDescription)")
              }
            }
          }
        }
      }
      for await response in group {
        switch response {
        case .agent(let name, let observation): result.observations[name] = observation
        case .service(let key, let health):
          result.health[key] = health
          await onHealth(result.health)
        }
      }
    }
    let git = await comparison(fleet, result.observations, known)
    result.drift = git.drift
    result.driftErrors = git.driftErrors
    result.changes = git.changes
    result.checkout = git.checkout
    result.history = git.history
    result.historyError = git.historyError
    return result
  }
}
