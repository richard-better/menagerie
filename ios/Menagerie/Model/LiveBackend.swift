import FleetKit
import Foundation
import Synchronization

/// The fleet in the fleet file, reached over the tailnet: agents over HTTP,
/// and history and rebuilds over Tailscale SSH, from the machines' own
/// checkouts with the Mac's own scripts.
@MainActor final class LiveBackend: FleetBackend {
  private let file: URL
  /// Keeps the file in step with the Mac's, when it is a paired Mac's copy.
  private let follower: FleetFollower?
  /// Tailscale's sign-in link while it holds a connection, then nil.
  private let signIn: @Sendable (URL?) -> Void
  init(file: URL, signIn: @escaping @Sendable (URL?) -> Void) {
    self.file = file
    follower = file == PairedFleet.file ? PairedFleet.pairing.map(FleetFollower.init) : nil
    self.signIn = signIn
  }

  func loadFleet() async throws -> Fleet {
    follower?.follow()
    return try await FleetFile.read(file).forPhone(follower?.pairing)
  }

  func poll(_ fleet: Fleet, known: [String: LiveReport]) async -> PollResult {
    await Poller.poll(fleet, known: known)
  }

  /// Machines whose checkout the history can come from: those that sync, the
  /// ones that answer first.
  private func sources(_ fleet: Fleet, reports: [String: LiveReport]) -> [String] {
    let candidates = fleet.order.filter {
      fleet.machines[$0]?.ssh != nil && fleet.machines[$0]?.sync != nil
    }
    let online = candidates.filter { reports[$0]?.freshReport() != nil }
    return online + candidates.filter { !online.contains($0) }
  }

  func history(_ fleet: Fleet, reports: [String: LiveReport]) async throws -> RemoteHistory.Result {
    let revisions = reports.values.compactMap { $0.report?.probes.revision.value }
      .flatMap { [$0.rev] + $0.generations.map(\.rev) }
    var failure: any Error = FleetError("No machine with ssh: and sync: to read the history from")
    for name in sources(fleet, reports: reports) {
      guard let machine = fleet.machines[name], let ssh = machine.ssh, let sync = machine.sync
      else { continue }
      do {
        let destination = try SSHDestination(ssh)
        let script = RemoteHistory.script(
          repo: sync.repo ?? ".", branch: fleet.branch, revisions: revisions)
        let output = OutputBuffer()
        let watch = SignInBanner(report: signIn)
        defer { watch.finish() }
        let status = try await SSHClient.run(
          RemoteRunner.shell(script), on: destination,
          streams: .init(
            banner: watch.banner, authenticated: watch.connected, output: output.append,
            errorOutput: output.appendError))
        guard status == 0 else {
          throw FleetError("\(name): " + (output.error.isEmpty ? "exit \(status)" : output.error))
        }
        return try RemoteHistory.parse(output.text, branch: fleet.branch)
      } catch {
        // Another machine would only ask for the same after a cancel.
        try Task.checkCancellation()
        failure = error
      }
    }
    throw failure
  }

  func run(_ job: SyncJob, fleet: Fleet) async {
    let name = job.machine
    do {
      guard let ssh = fleet.machines[name]?.ssh else {
        throw FleetError("\(name) has no ssh: in the fleet file")
      }
      let destination = try SSHDestination(ssh)
      let script = try RebuildScript.remote(job.action, fleet: fleet, name: name)
      job.append("▸ " + RebuildScript.label(job.action, name: name) + "\n")
      var remote = RemoteJob(ssh: ssh)
      JobRecords.save(.init(machine: name, job: remote, action: job.action))
      job.remote = remote
      do {
        remote = try await RemoteRunner.start(
          script, job: remote, on: destination, events: events(for: job))
      } catch {
        // A start that failed may still have gone through if the app was
        // suspended in the middle; only a refusal is known to have ended it.
        if !(error is CancellationError) { JobRecords.remove(machine: name) }
        throw error
      }
      job.remote = remote
      JobRecords.save(.init(machine: name, job: remote, action: job.action))
      try await follow(job, remote: remote, destination: destination)
    } catch {
      job.finish(.failed(String(describing: error)))
    }
  }

  /// Follows a started job to its end and records how it went.
  private func follow(_ job: SyncJob, remote: RemoteJob, destination: SSHDestination)
    async throws
  {
    let ending = try await RemoteRunner.follow(remote, on: destination, events: events(for: job))
    JobRecords.remove(machine: job.machine)
    switch ending {
    case .exit(0): job.finish(.succeeded)
    case .exit(let status):
      job.finish(job.stopping ? .cancelled : .failed("Failed with exit status \(status)"))
    case .lost:
      job.finish(
        job.stopping ? .cancelled : .failed("The rebuild ended without saying how it went"))
    case .gone: job.finish(.failed("That rebuild is no longer on the machine"))
    }
  }

  private func events(for job: SyncJob) -> RemoteRunner.Events {
    let signIn = signIn
    // The main queue keeps the pieces in the order they came.
    return RemoteRunner.Events(
      signIn: { url in
        signIn(url)
        DispatchQueue.main.async { MainActor.assumeIsolated { job.signIn = url } }
      },
      output: { output in
        DispatchQueue.main.async { MainActor.assumeIsolated { job.append(output) } }
      }
    )
  }

  func cancel(_ job: SyncJob, fleet: Fleet) async {
    guard !job.stopping, let remote = job.remote, let ssh = fleet.machines[job.machine]?.ssh,
      let destination = try? SSHDestination(ssh)
    else { return }
    job.stopping = true
    do {
      if try await !RemoteRunner.cancel(remote, on: destination) {
        job.append("\nThis rebuild runs as root and cannot be stopped from here. Waiting for it…\n")
      }
    } catch {
      job.stopping = false
      job.append("\nCould not reach the machine to stop the rebuild: \(error)\n")
    }
  }

  func disk(_ name: String, fleet: Fleet, scan: Bool) async throws -> DiskReport {
    guard let agent = fleet.machines[name]?.agent else {
      throw FleetError("\(name) has no agent: in the fleet file")
    }
    return try await scan ? DiskClient.scan(agent: agent) : DiskClient.report(agent: agent)
  }

  func choices(fresh: Bool) async -> [ChoicePlugin] {
    guard let follower else { return [] }
    if fresh { await follower.followChoices() }
    return PairedFleet.choices
  }
  func ask(_ request: ChoiceRequest, _ plugin: ChoicePlugin, fleet: Fleet) async throws
    -> ChoiceList
  {
    guard let ssh = fleet.machines[plugin.machine]?.ssh else {
      throw FleetError("\(plugin.machine) has no ssh: in the fleet file")
    }
    let destination = try SSHDestination(ssh)
    let signIn = signIn
    let runner = ChoiceRunner { input in
      try await RemoteRunner.output(
        of: ChoiceRunner.shell, input: input, on: destination,
        within: .seconds(ChoiceRunner.timeout), signIn: signIn)
    }
    return try await runner(request, plugin)
  }
  func ownAddresses() -> [String] { TailnetInterface.addresses() }

  func screen(_ name: String, fleet: Fleet) async -> SharedScreen? {
    guard let machine = fleet.machines[name], let address = ScreenAddress(machine, name: name),
      await address.answers()
    else { return nil }
    return SharedScreen(address: address)
  }

  func resumable(_ fleet: Fleet) -> [SyncJob] {
    JobRecords.all.compactMap { record in
      guard let ssh = fleet.machines[record.machine]?.ssh, ssh == record.job.ssh,
        let destination = try? SSHDestination(ssh)
      else {
        JobRecords.remove(machine: record.machine)
        return nil
      }
      let job = SyncJob(machine: record.machine, action: record.action)
      job.remote = record.job
      job.append("Following the rebuild this app started earlier.\n")
      job.task = Task { [weak self] in
        do {
          try await self?.follow(job, remote: record.job, destination: destination)
        } catch {
          job.finish(.failed(String(describing: error)))
        }
      }
      return job
    }
  }
}

/// A command's output, collected from the connection's callbacks.
final class OutputBuffer: Sendable {
  private let data = Mutex((output: Data(), error: Data()))
  var append: @Sendable (Data) -> Void { { [self] chunk in data.withLock { $0.output += chunk } } }
  var appendError: @Sendable (Data) -> Void {
    { [self] chunk in data.withLock { $0.error += chunk } }
  }
  var text: String { String(decoding: data.withLock { $0.output }, as: UTF8.self) }
  var error: String {
    String(decoding: data.withLock { $0.error }, as: UTF8.self)
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }
}
