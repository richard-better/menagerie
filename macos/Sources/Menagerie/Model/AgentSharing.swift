import MenagerieCore
import Observation
import ServiceManagement

/// This Mac's own agent and whether the tailnet can reach it, as Settings and
/// this Mac's page show and change them.
@MainActor @Observable final class AgentSharing {
  @ObservationIgnored let agent = BundledAgent()
  private(set) var state = BundledAgent.State.off
  private(set) var published = false
  /// Set while a change is on its way.
  private(set) var busy = false
  private(set) var problem: String?
  var running: Bool { state == .on || state == .elsewhere }
  /// The app has an agent to run and nothing else does the job.
  var canStart: Bool { agent != nil && state == .off && !busy }
  /// What is shared can be taken back with no agent running.
  var canPublish: Bool { (running || published) && Tailnet.executable != nil }

  func look() async {
    guard let agent, !busy else { return }
    state = await agent.state()
    await readPublished(agent)
  }
  /// Has launchd run the agent of this version of the app, if it is on.
  func refresh() async {
    guard let agent else { return }
    await change { try await agent.refresh() }
  }
  func run(_ on: Bool) async {
    guard let agent else { return }
    await change {
      if on {
        // Another agent may have started since the last look.
        guard await !agent.answers() else { return }
        try agent.start()
        // Its first report takes a moment.
        for _ in 0..<20 where await agent.state() == .on {
          if await agent.answers() { return }
          try await Task.sleep(for: .milliseconds(250))
        }
      } else {
        try await agent.stop()
        // Nothing is left behind the address.
        try await self.publishing(false, agent)
      }
    }
  }
  func publish(_ on: Bool) async {
    guard let agent else { return }
    await change { try await self.publishing(on, agent) }
  }
  func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }

  private func publishing(_ on: Bool, _ agent: BundledAgent) async throws {
    guard Tailnet.executable != nil else { return }
    try await Task.detached {
      let address = PublishedAgent(port: agent.port)
      if on { try address.start() } else { try address.stop() }
    }.value
  }
  private func readPublished(_ agent: BundledAgent) async {
    published = await Task.detached {
      (try? PublishedAgent(port: agent.port).state()) == .on
    }.value
  }
  private func change(_ action: () async throws -> Void) async {
    guard !busy else { return }
    busy = true
    problem = nil
    do { try await action() } catch {
      problem = (error as? FleetError)?.description ?? error.localizedDescription
    }
    busy = false
    await look()
  }
}
