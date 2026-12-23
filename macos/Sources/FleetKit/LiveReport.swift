import Foundation

public struct LiveReport: Sendable {
  public var report: AgentStatus?
  public var received: Date?
  public var error: String?
  /// What the owner's scripts left on the machine; nil when its agent is too
  /// old to say, or does not say it to this device.
  public var readings: CustomReadings?
  public init(
    report: AgentStatus? = nil, received: Date? = nil, error: String? = nil,
    readings: CustomReadings? = nil
  ) {
    self.report = report
    self.received = received
    self.error = error
    self.readings = readings
  }
  public func freshReport(now: Date = Date()) -> AgentStatus? {
    guard let received, now.timeIntervalSince(received) < 35 else { return nil }
    return report
  }
  /// The rows of its scripts, while the report they came with is fresh.
  public func readingLines(now: Date = Date()) -> [CustomReadings.Line] {
    freshReport(now: now) == nil ? [] : readings?.lines ?? []
  }
  /// When the machine last read which commit it runs, on this device's clock.
  /// Its agent looks every few seconds, so a report can arrive after a rebuild
  /// and still name the commit before it.
  public var revisionRead: Date? {
    guard let received, let report, let at = report.probes.revision.at else { return nil }
    // As fractions: an agent can send any two integers, whose difference may be none.
    return received.addingTimeInterval(-max(0, Double(report.agent.now) - Double(at)) / 1000)
  }
  /// `rebuilt` is when a rebuild from here last ended: how far the machine was
  /// behind before it says nothing any more.
  public func status(
    machine: Machine, drift: [String: Counts], rebuilt: Date? = nil, now: Date = Date()
  ) -> MachineStatus {
    guard machine.agent != nil else { return .noAgent }
    guard let report = freshReport(now: now) else { return .offline }
    if let rebuilt, revisionRead.map({ $0 < rebuilt }) ?? true { return .online }
    guard report.probes.revision.isFresh(now: report.agent.now),
      let revision = report.probes.revision.value, let counts = drift[revision.rev]
    else { return .online }
    return counts.ahead == 0 && counts.behind == 0
      ? .inSync(dirty: revision.dirty)
      : .drift(ahead: counts.ahead, behind: counts.behind, dirty: revision.dirty)
  }
}
public struct Counts: Sendable, Equatable {
  public var ahead: Int
  public var behind: Int
  public init(ahead: Int, behind: Int) {
    self.ahead = ahead
    self.behind = behind
  }
  public static func parse(_ text: String) throws -> Counts {
    let parts = text.split(whereSeparator: \.isWhitespace)
    guard parts.count == 2, let behind = Int(parts[0]), let ahead = Int(parts[1]), behind >= 0,
      ahead >= 0
    else { throw FleetError("Unexpected git counts") }
    return Counts(ahead: ahead, behind: behind)
  }
}
