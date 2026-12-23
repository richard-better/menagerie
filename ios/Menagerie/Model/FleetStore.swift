import FleetKit
import Foundation
import Observation

/// The fleet as the app shows it: the fleet file, each agent's last report,
/// service health, the configuration repo's history and the rebuilds running.
/// It reads the real fleet (`LiveBackend`) or the made-up one (`DemoBackend`).
@MainActor @Observable final class FleetStore {
  enum Source: Equatable {
    /// No fleet file yet: the app offers to open one or show the demo.
    case none
    case demo
    case file(URL)
  }
  private(set) var source: Source
  private(set) var fleet = Fleet.empty
  /// Why the fleet file could not be read. The last fleet that worked stays.
  private(set) var fleetProblem: String?
  private(set) var reports: [String: LiveReport] = [:]
  private(set) var healthChecks: [String: String] = [:]
  private(set) var drift: [String: Counts] = [:]
  private(set) var gitHistory: GitHistory?
  /// Why the history could not be read from any machine.
  private(set) var historyProblem: String?
  private(set) var jobs: [String: SyncJob] = [:]
  /// Each machine's disk scan, as far as the app has followed it.
  private(set) var disks: [String: DiskState] = [:]
  /// The owner's choices, from their Mac, and what each offers now.
  private(set) var choicePlugins: [ChoicePlugin] = []
  private(set) var choices = Choices()
  /// This iPhone on the tailnet.
  private(set) var ownAddresses: [String] = []
  /// Tailscale's sign-in link while it holds a connection for a check.
  private(set) var signIn: URL?
  /// The person closed the sign-in page: it stays closed until they ask for it,
  /// or start something that needs it.
  private(set) var signInDismissed = false
  /// The sign-in page to show.
  var pendingSignIn: URL? { signInDismissed ? nil : signIn }
  func dismissSignIn() { signInDismissed = true }
  /// Opens the sign-in page again after it was closed.
  func showSignIn() { signInDismissed = false }
  /// The graph laid out from `gitHistory`.
  private(set) var graph = CommitHistory<GitHistory.Commit>([])
  private(set) var lanes: UInt = 1

  @ObservationIgnored private var backend: (any FleetBackend)?
  @ObservationIgnored private var historyLoaded: (revisions: Set<String>, at: Date)?
  @ObservationIgnored private var polling = false
  /// A forced refresh asked for while another ran, to run after it.
  @ObservationIgnored private var forceAgain = false
  /// The history being read. It can wait on a sign-in for as long as that
  /// takes, so nothing else waits for it.
  @ObservationIgnored private var historyTask: Task<Void, Never>?
  private static let sourceKey = "fleetSource"

  init() {
    let saved = UserDefaults.standard.string(forKey: Self.sourceKey)
    if saved == "demo" {
      source = .demo
    } else if let url = FleetFile.location {
      source = .file(url)
    } else {
      source = .none
    }
    backend = makeBackend()
  }

  // MARK: Choosing the fleet

  func useDemo() {
    UserDefaults.standard.set("demo", forKey: Self.sourceKey)
    switchTo(.demo)
  }
  /// Back from the demo to the fleet file, or to choosing one.
  func leaveDemo() {
    UserDefaults.standard.set("file", forKey: Self.sourceKey)
    switchTo(FleetFile.location.map(Source.file) ?? .none)
  }
  func open(_ url: URL) {
    do {
      try FleetFile.choose(url)
    } catch {
      fleetProblem =
        "Could not keep access to \(url.lastPathComponent): \(error.localizedDescription)"
      return
    }
    PairedFleet.forget()
    UserDefaults.standard.set("file", forKey: Self.sourceKey)
    switchTo(FleetFile.location.map(Source.file) ?? .none)
  }
  /// The Mac this iPhone follows.
  private(set) var pairedMac = PairedFleet.pairing?.mac
  /// Takes the fleet of the Mac that showed `invitation`, in place of any other.
  func pair(_ invitation: PairingInvitation) async throws {
    switch try await PairingClient.pair(invitation) {
    case .refused(let reason): throw FleetError(reason)
    case .paired(let pairing, let fleet, let hostKeys):
      try Task.checkCancellation()
      try PairedFleet.save(pairing, fleet: fleet)
      HostKeys.trust(hostKeys)
      FleetFile.forget()
      UserDefaults.standard.set("file", forKey: Self.sourceKey)
      switchTo(.file(PairedFleet.file))
    }
  }
  private func switchTo(_ source: Source) {
    for job in jobs.values { job.task?.cancel() }
    jobs = [:]
    historyTask?.cancel()
    historyTask = nil
    signIn = nil
    signInDismissed = false
    self.source = source
    pairedMac = PairedFleet.pairing?.mac
    fleet = .empty
    fleetProblem = nil
    reports = [:]
    healthChecks = [:]
    drift = [:]
    setHistory(nil)
    historyProblem = nil
    historyLoaded = nil
    disks = [:]
    choicePlugins = []
    choices = Choices()
    backend = makeBackend()
    Task { await refresh(force: true) }
  }
  private func makeBackend() -> (any FleetBackend)? {
    switch source {
    case .none: return nil
    case .demo: return DemoBackend()
    case .file(let url):
      let watch = SignInWatch()
      let backend = LiveBackend(file: url) { url in
        DispatchQueue.main.async { MainActor.assumeIsolated { watch.report(url) } }
      }
      watch.report = { [weak self, weak backend] url in
        // A fleet left behind may still be closing its connections.
        guard let self, let backend, self.backend === backend else { return }
        signIn = url
      }
      return backend
    }
  }

  // MARK: Reading the fleet

  var snapshot: FleetSnapshot {
    FleetSnapshot(
      fleet: fleet, reports: reports, drift: drift, health: healthChecks,
      subjects: Dictionary(
        (gitHistory?.commits ?? []).map { ($0.hash, $0.subject) }, uniquingKeysWith: { a, _ in a }),
      taken: .now)
  }
  func status(_ name: String) -> MachineStatus {
    guard let machine = fleet.machines[name] else { return .noAgent }
    return (reports[name] ?? LiveReport()).status(
      machine: machine, drift: drift, rebuilt: jobs[name]?.ended)
  }
  func report(_ name: String) -> AgentStatus? { reports[name]?.report }
  func health(_ name: String, service index: Int) -> String? { healthChecks["\(name)/\(index)"] }
  /// Whether the phone can do `action` on `name`: it has an SSH destination, and
  /// syncs in a way of Menagerie's own. The owner's plugins are on their Mac.
  func can(_ action: RebuildAction, on name: String) -> Bool {
    guard let machine = fleet.machines[name], let sync = machine.sync,
      source == .demo || machine.ssh != nil
    else { return false }
    return (try? RebuildScript.steps(action, plugin: RebuildScript.plugin(sync, from: [:]))) != nil
  }

  /// Reads the fleet file again, polls the agents, and reloads the history when
  /// a machine runs a commit it has not placed, or when `force`d.
  func refresh(force: Bool = false) async {
    guard let backend else { return }
    guard !polling else {
      forceAgain = forceAgain || force
      return
    }
    polling = true
    defer {
      polling = false
      if forceAgain {
        forceAgain = false
        Task { await refresh(force: true) }
      }
    }
    let loaded: Result<Fleet, any Error>
    do { loaded = .success(try await backend.loadFleet()) } catch { loaded = .failure(error) }
    // Another fleet may have been chosen meanwhile: this one's answers are not its.
    // And what was cut short says nothing about the machines.
    guard self.backend === backend, !Task.isCancelled else { return }
    switch loaded {
    case .success(let fleet):
      self.fleet = fleet
      fleetProblem = nil
    case .failure(let error): fleetProblem = String(describing: error)
    }
    if jobs.isEmpty {
      for job in backend.resumable(fleet) { jobs[job.machine] = job }
    }
    let result = await backend.poll(fleet, known: reports)
    guard self.backend === backend, !Task.isCancelled else { return }
    for (name, var observation) in result.observations {
      // A failed poll keeps the last report, which ages into offline.
      if observation.report == nil {
        observation.report = reports[name]?.report
        observation.received = reports[name]?.received
        observation.readings = reports[name]?.readings
      }
      reports[name] = observation
    }
    healthChecks = result.health
    readChoices(again: force)
    let revisions = Set(reports.values.compactMap { $0.report?.probes.revision.value?.rev })
    let stale = historyLoaded.map { Date.now.timeIntervalSince($0.at) > 300 } ?? true
    if force || stale || historyLoaded?.revisions != revisions {
      loadHistory(revisions: revisions)
    }
  }
  private func loadHistory(revisions: Set<String>) {
    guard let backend, historyTask == nil else { return }
    historyLoaded = (revisions, .now)
    historyTask = Task {
      let read: Result<RemoteHistory.Result, any Error>
      do {
        read = .success(try await backend.history(fleet, reports: reports))
      } catch { read = .failure(error) }
      guard self.backend === backend else { return }
      historyTask = nil
      switch read {
      case .success(let result):
        drift = result.drift
        setHistory(result.history)
        historyProblem = nil
      case .failure(let error): historyProblem = String(describing: error)
      }
    }
  }
  private func setHistory(_ history: GitHistory?) {
    gitHistory = history
    graph = CommitHistory(history?.commits ?? [])
    lanes =
      graph.entries.map { entry in
        entry.lines.flatMap { [$0.childIndex, $0.parentIndex].compactMap { $0 } }
          .reduce(entry.dotOffset ?? 0, max) + 1
      }.max() ?? 1
  }

  /// The graph's rows as `name` sees them: which commits it built, which it
  /// runs and is missing, and which other machines run each commit.
  func history(_ name: String) -> [HistoryItem] {
    let revision = reports[name]?.report?.probes.revision.value
    let parents = Dictionary(
      (gitHistory?.commits ?? []).map { ($0.hash, $0.parents) }, uniquingKeysWith: { a, _ in a })
    let ancestors = { (rev: String) -> Set<String> in
      var seen: Set<String> = []
      var stack = [rev]
      while let next = stack.popLast() {
        guard parents[next] != nil, seen.insert(next).inserted else { continue }
        stack.append(contentsOf: parents[next] ?? [])
      }
      return seen
    }
    let tip = gitHistory?.upstream
    // A commit outside the loaded history leaves what is missing unknown.
    let missing: Set<String> =
      if let tip, let running = revision?.rev, parents[running] != nil {
        ancestors(tip).subtracting(ancestors(running))
      } else { [] }
    let others = fleet.order.filter { $0 != name && status($0).online }
    let runs = { (other: String) in self.reports[other]?.report?.probes.revision.value?.rev }
    return graph.entries.map { entry in
      let rev = entry.commit.hash
      return HistoryItem(
        entry: entry, generation: revision?.generations.last { $0.rev == rev }?.number,
        running: revision?.rev == rev, missing: missing.contains(rev), tip: rev == tip,
        machines: others.filter { runs($0) == rev })
    }
  }

  // MARK: Choosing

  /// Reads what there is to choose. Like the history, it can wait on a sign-in,
  /// so nothing waits for it.
  private func readChoices(again: Bool) {
    guard let backend else { return }
    let (choices, fleet) = (choices, fleet)
    Task {
      let plugins = await backend.choices(fresh: false)
      guard self.backend === backend else { return }
      choicePlugins = plugins
      ownAddresses = backend.ownAddresses()
      await choices.read(plugins, again: again) {
        try await backend.ask($0, $1, fleet: fleet)
      }
    }
  }
  func choose(_ option: String, _ offer: Offer) async {
    guard let backend else { return }
    let fleet = fleet
    signInDismissed = false
    await choices.choose(
      option, for: offer.subject.id, offer.plugin,
      current: {
        let plugins = await backend.choices(fresh: true)
        if self.backend === backend { choicePlugins = plugins }
        return plugins
      }, ask: { try await backend.ask($0, $1, fleet: fleet) })
  }

  // MARK: Rebuilding

  @discardableResult func run(_ action: RebuildAction, on name: String) -> SyncJob? {
    guard jobs[name]?.running != true, can(action, on: name), let backend else { return jobs[name] }
    let job = SyncJob(machine: name, action: action)
    jobs[name] = job
    signInDismissed = false
    let fleet = fleet
    job.task = Task { [weak self] in
      await backend.run(job, fleet: fleet)
      await self?.settle(job)
    }
    return job
  }
  /// Asks until the machine says what it runs after `job`, then reads the
  /// history afresh to place it.
  private func settle(_ job: SyncJob) async {
    for _ in 0..<20 {
      await refresh()
      let read = reports[job.machine]?.revisionRead
      if let read, let ended = job.ended, read >= ended { break }
      try? await Task.sleep(for: .seconds(1))
    }
    await refresh(force: true)
  }
  // MARK: Disks

  /// `name` has an agent to scan its disk.
  func canShowDisk(_ name: String) -> Bool { fleet.machines[name]?.agent != nil }
  /// Asks `name`'s agent for its disk scan, and keeps asking every second while
  /// one runs, until the scan ends or the task is cancelled. A disk never
  /// scanned is scanned; `scan` scans it again.
  func followDisk(_ name: String, scan: Bool) async {
    guard let backend else { return }
    var scan = scan
    while !Task.isCancelled {
      let fleet = fleet
      do {
        var answer = try await backend.disk(name, fleet: fleet, scan: scan)
        if !scan, answer.last == nil, answer.scanning == nil, answer.error == nil {
          answer = try await backend.disk(name, fleet: fleet, scan: true)
        }
        scan = false
        guard !Task.isCancelled else { return }
        disks[name, default: DiskState()].report = answer
        disks[name]?.error = nil
        if answer.scanning == nil { return }
      } catch {
        guard !Task.isCancelled else { return }
        disks[name, default: DiskState()].error =
          (error as? FleetError)?.description ?? error.localizedDescription
        // No longer followed, so no longer shown as running.
        disks[name]?.report?.scanning = nil
        return
      }
      try? await Task.sleep(for: .seconds(1))
    }
  }

  /// The screen `name` shares, if it shares one now.
  func sharedScreen(_ name: String) async -> SharedScreen? {
    await backend?.screen(name, fleet: fleet)
  }

  func cancel(_ name: String) {
    guard let job = jobs[name], job.running, let backend else { return }
    let fleet = fleet
    Task { await backend.cancel(job, fleet: fleet) }
  }
}

/// Passes a backend's sign-in links on to the store, which can only tell whose
/// they are once the backend exists.
@MainActor private final class SignInWatch {
  var report: (URL?) -> Void = { _ in }
}
