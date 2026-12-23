import AppKit
import MenagerieCore
import Observation
import ScreenKit

@MainActor @Observable final class Model {
  #if MENAGERIE_MESH
    var fleet: Fleet? {
      didSet {
        guard fleet != oldValue else { return }
        let preview = fleet.map(MeshPreview.init)
        if preview?.names != mesh?.names || preview?.host != mesh?.host { mesh = preview }
      }
    }
    var mesh: MeshPreview?
  #else
    var fleet: Fleet?
  #endif
  var singleMachine: Bool { fleet?.machines.count == 1 }
  /// There is no fleet file, so the fleet is this Mac alone.
  private(set) var isOnlyThisMac = false
  /// Whether the checkout is a Nix configuration, with flake inputs to update.
  var usesNix: Bool {
    fleet?.repoPath != nil
      && fleet?.machines.values.contains { $0.sync?.preset.isNix ?? false } == true
  }
  /// Why the fleet file is not in use. A file that stops parsing leaves the
  /// last fleet it gave in place, with its terminals and reports.
  enum FleetProblem: Equatable {
    case missing
    case invalid(String)
  }
  var fleetProblem: FleetProblem?
  /// Why the last action could not start, until the next one or a dismissal.
  var error: String?
  /// The selected machine; choosing another leaves any focused view.
  var selected = "" {
    didSet {
      if selected != oldValue {
        focus = nil
        terminalUser = nil
      }
    }
  }
  var observations: [String: LiveReport] = [:]
  /// This Mac's plugins, as the agent in the app reads them.
  var plugins: [LocalPlugin] = []
  var pluginProblem: String?
  let pluginStore = LocalPlugins()
  /// What the owner's choices offer, by plugin.
  var choices: [String: ChoiceState] = [:]
  /// Tests put their own here.
  var makeChoiceRunner: (ChoicePlugin, Fleet) throws -> ChoiceRunner = {
    try ChoiceRunner($0, fleet: $1)
  }
  var health: [String: String] = [:]
  var drift: [String: Counts] = [:]
  var driftErrors: [String: String] = [:]
  var changes: [String: String] = [:]
  var checkout: Checkout?
  /// Polling reads the fleet repository on this Mac, even for remote builds.
  var checkoutNotice: Checkout? {
    guard let machine = fleet?.machines[selected], Deployment.isLocal(selected, machine),
      let checkout, checkout.dirty || checkout.counts.ahead > 0 || checkout.counts.behind > 0
    else { return nil }
    return checkout
  }
  /// Recent commits of the checkout, with where origin, HEAD and each machine sit.
  var history: GitHistory?
  var historyError: String?
  var updated: Date?
  var isCommitSheetPresented = false
  var isPairing = false
  let sharing = AgentSharing()
  let flakes = FlakeState()
  var nixProfile: NixProfile? {
    fleet?.machines[selected].flatMap { NixProfile(selected, machine: $0) }
  }
  var isShell: Bool {
    if case .peerShell = focus { return true }
    return focus == .terminal
  }
  var showsTailnet: Bool { focus == .tailnet }
  var discoveryRevision = 0
  var inventory: Tailnet?
  var discoveryProblem: String?
  var addingPeer: String?
  var shouldReadTailnet: Bool {
    showsTailnet || fleet?.machines.values.contains { $0.tailscale != nil } == true
  }
  @ObservationIgnored var readTailnet: @Sendable () throws -> Tailnet = { try Tailnet.read() }
  private var peerSessions: [TerminalID: TerminalSession] = [:]
  var peerSession: TerminalSession? {
    guard case .peerShell(let id, _) = focus else { return nil }
    return peerSessions[id]
  }

  func connect(_ peer: Tailnet.Peer, user: String) {
    guard let command = peer.shell(user: user) else { return }
    let id = TerminalID(peer.id, user: user)
    if peerSessions[id]?.destination != command || peerSessions[id]?.transport.finished == true {
      peerSessions[id] = TerminalSession(shell: command)
    }
    focus = .peerShell(id, peer.name)
  }

  var focus: Focus? {
    didSet {
      // Nobody watches the screen any more.
      if oldValue == .screen, focus != .screen {
        screen?.end()
        screen = nil
      }
    }
  }
  var screenAddresses: [String: ScreenAddress] = [:]
  /// The screen in focus.
  var screen: ScreenConnection?
  enum Focus: Equatable {
    #if MENAGERIE_MESH
      case mesh
    #endif
    case tailnet
    case peerShell(TerminalID, String)
    case history, terminal, screen, sync, disk, inputs
    indirect case explorer(returnTo: Focus?)
    case trace(TraceStore.Record.ID)
  }
  var selectedTab: ExplorerTab?
  let explorerDefaults: UserDefaults

  func goBack() {
    switch focus {
    case .peerShell: focus = fleet == nil ? nil : .tailnet
    case .trace: focus = .history
    case .explorer(returnTo: .disk) where canShowDisk: showDisk()
    case .explorer(returnTo: .disk): focus = nil
    case .explorer(let origin): focus = origin
    default: focus = nil
    }
  }
  var canPreviewSync: Bool { nixProfile != nil && fleet?.repoPath != nil }
  /// The sync in focus shows its trace rather than its log.
  var showsTrace = false
  /// The traces of finished jobs, oldest first.
  private(set) var traceRecords: [TraceStore.Record] = []
  /// The newest trace of a successful build that made `generation` on `name`.
  func buildTrace(_ name: String, generation: UInt64) -> TraceStore.Record? {
    traceRecords.last {
      $0.fleet == fleetPath && $0.machine == name && $0.generation == generation
        && $0.failure == nil
    }
  }
  /// The saved trace in focus, read as it opens.
  private(set) var openedTrace: (record: TraceStore.Record, trace: Trace)?
  func showTrace(_ id: TraceStore.Record.ID) {
    guard let record = traceRecords.first(where: { $0.id == id }),
      let trace = traceStore.trace(id)
    else { return }
    openedTrace = (record, trace)
    focus = .trace(id)
  }
  /// Each machine's disk scan, as far as the window has followed it.
  var disks: [String: DiskState] = [:]
  /// Follows the selected machine's disk scan while its disk is in focus.
  @ObservationIgnored var diskFollower: Task<Void, Never>?
  /// Machines whose terminal is in a window of its own rather than the panel.
  var detachedTerminals: Set<TerminalID> = []
  var terminalUser: String?
  var terminalID: TerminalID { TerminalID(selected, user: terminalUser) }
  /// The commit a machine reports it was built from, while its report is fresh.
  func revision(_ name: String, now: Date = Date()) -> String? {
    guard let report = detailsReport(name, now: now),
      report.probes.revision.isFresh(now: report.agent.now)
    else { return nil }
    return report.probes.revision.value?.rev
  }
  /// Clears a finished job's result from the window and the popover.
  func dismissJob(_ name: String) {
    if jobs[name]?.running == false { jobs[name] = nil }
  }
  var jobs: [String: Job] = [:]
  var files: [Change] = []
  var included: Set<String> = []
  var message = ""
  var commitNote = ""
  var committing = false
  var drafting = false
  var terminals: [TerminalID: TerminalSession] = [:]
  /// A rollback or switch from the history, waiting for confirmation.
  struct DeployRequest: Equatable {
    var machine: String
    var action: Deployment.Action
  }
  var deployRequest: DeployRequest?
  var isConfirmingDeploy: Bool {
    get { deployRequest != nil }
    set { if !newValue { deployRequest = nil } }
  }
  func request(_ action: Deployment.Action, on name: String) {
    guard fleet?.machines[name]?.sync != nil else { return }
    deployRequest = DeployRequest(machine: name, action: action)
  }
  /// Runs the confirmed request and shows its log as it runs.
  func confirmDeploy() {
    guard let request = deployRequest else { return }
    deployRequest = nil
    if deploy(request.machine, action: request.action) != nil { focus = .sync }
  }
  /// The generations a machine reports, oldest first, while its report is fresh.
  func generations(_ name: String, now: Date = Date()) -> [Revision.Generation] {
    guard let report = detailsReport(name, now: now),
      report.probes.revision.isFresh(now: report.agent.now)
    else { return [] }
    return report.probes.revision.value?.generations ?? []
  }
  /// The generation a machine runs, when it reports one.
  func runningGeneration(_ name: String, now: Date = Date()) -> UInt64? {
    guard let report = detailsReport(name, now: now),
      report.probes.revision.isFresh(now: report.agent.now)
    else { return nil }
    return report.probes.revision.value?.generation
  }
  struct CommitContext: Equatable {
    var repo: String
    var branch: String
    var draftCommand: String?
  }
  private(set) var commitContext: CommitContext?
  private var commitGeneration = 0
  private(set) var loadingChanges = false
  private var mutatingCheckouts: Set<String> = []
  private var resolvingCheckout = false
  private func context(for fleet: Fleet?) -> CommitContext? {
    guard let fleet, let repo = fleet.repoPath else { return nil }
    return CommitContext(repo: repo, branch: fleet.branch, draftCommand: fleet.commitMessage)
  }
  private func invalidateCommitPage() {
    commitGeneration += 1
    commitContext = nil
    loadingChanges = false
    files = []
    included = []
    message = ""
    commitNote = ""
    drafting = false
  }
  private func claim(_ paths: [String], cancel: Cancellation = Cancellation()) async -> Set<String>?
  {
    let keys: Set<String>
    do {
      keys = try await Task.detached {
        Set(try paths.map { try CheckoutMutation.key($0, cancel: cancel) })
      }.value
    } catch {
      self.error = String(describing: error)
      return nil
    }
    guard mutatingCheckouts.isDisjoint(with: keys) else {
      error = "A job is already mutating this checkout"
      return nil
    }
    mutatingCheckouts.formUnion(keys)
    return keys
  }
  /// Terminals in their own windows outlive the fleet window; one shown in its
  /// panel ends with it.
  func closeWindow() {
    for name in Array(terminals.keys) where !detachedTerminals.contains(name) {
      closeTerminal(name)
    }
    peerSessions.removeAll()
    if case .peerShell = focus { goBack() }
    if focus == .terminal || focus == .screen { focus = nil }
    if isCommitSheetPresented { isCommitSheetPresented = false }
    if isPairing { isPairing = false }
    if commitContext != nil && !committing { invalidateCommitPage() }
    if !committing && !drafting {
      if !files.isEmpty { files = [] }
      if !included.isEmpty { included = [] }
      if !message.isEmpty { message = "" }
      if !commitNote.isEmpty { commitNote = "" }
    }
  }
  /// What stands between the fleet file and the fleet on screen, in words.
  var fleetProblemNote: String? {
    if isOnlyThisMac && fleetProblem == .missing { return nil }
    return switch fleetProblem {
    case .invalid(let reason):
      fleet == nil || isOnlyThisMac
        ? "The fleet file can’t be read: \(reason)"
        : "Still showing the last fleet that worked. The fleet file can’t be read: \(reason)"
    case .missing where fleet != nil:
      "Still showing the last fleet that worked. The fleet file is gone."
    default: nil
    }
  }
  var canDeploySelected: Bool {
    fleet?.machines[selected]?.sync != nil && jobs[selected]?.running != true
  }
  /// Syncs the selected machine and shows its log as it runs.
  func syncSelected() {
    if deploy(selected, action: .sync) != nil { focus = .sync }
  }
  func refresh() {
    if shouldReadTailnet { discoveryRevision += 1 }
    Task {
      await reload()
      await poll()
    }
  }
  /// Moves the selection through the fleet order, wrapping at either end.
  func select(offset: Int) {
    guard let order = fleet?.order, !order.isEmpty else { return }
    let index = order.firstIndex(of: selected) ?? 0
    selected = order[((index + offset) % order.count + order.count) % order.count]
  }
  var canOpenTerminal: Bool { canOpenTerminal(selected) }
  func canOpenTerminal(_ name: String) -> Bool {
    guard let machine = fleet?.machines[name] else { return false }
    return TerminalSession.command(machine: machine, name: name) != nil
  }
  /// The machine's shell session, reusing a live one and replacing a finished one.
  @discardableResult func startTerminal(_ id: TerminalID) -> TerminalSession? {
    guard let machine = fleet?.machines[id.name],
      TerminalSession.command(machine: machine, name: id.name, user: id.user) != nil
    else { return nil }
    if terminals[id] == nil || terminals[id]?.transport.finished == true {
      terminals[id] = TerminalSession(machine: machine, name: id.name, user: id.user)
    }
    return terminals[id]
  }
  func closeTerminal(_ id: TerminalID) {
    terminals.removeValue(forKey: id)?.transport.stop()
  }

  private(set) var generation = 0
  let fleetPath: String
  private let notifications: DeploymentNotifications
  private let store: JobStore
  let traceStore: TraceStore
  private let hostname: String
  init(
    path: String = Fleet.path, hostname: String = Deployment.hostname,
    notifications: DeploymentNotifications = .shared,
    store: JobStore = JobStore(), traces: TraceStore = TraceStore(),
    explorerDefaults: UserDefaults = .standard
  ) {
    self.explorerDefaults = explorerDefaults
    fleetPath = path
    self.hostname = hostname.isEmpty ? "This Mac" : hostname
    self.notifications = notifications
    self.store = store
    traceStore = traces
    traceRecords = traces.records
  }
  private var started = false
  private var polling = false
  private var comparing = false
  var attention: Int { fleet?.order.filter { status($0).needsSync }.count ?? 0 }
  func status(_ name: String) -> MachineStatus {
    guard let machine = fleet?.machines[name] else { return .noAgent }
    if machine.agent == nil, let peer = discoveredPeer(machine) {
      return peer.online ? .online : .offline
    }
    return (observations[name] ?? LiveReport()).status(
      machine: machine, drift: drift, rebuilt: jobs[name]?.ended)
  }
  func detailsReport(_ name: String, now: Date = Date()) -> AgentStatus? {
    observations[name]?.freshReport(now: now)
  }
  func missingChanges(_ name: String, now: Date = Date()) -> String? {
    guard let report = detailsReport(name, now: now),
      report.probes.revision.isFresh(now: report.agent.now),
      let revision = report.probes.revision.value
    else { return nil }
    return changes[revision.rev]
  }
  func comparisonNote(_ name: String, now: Date = Date()) -> String? {
    guard fleet?.machines[name]?.sync != nil else { return nil }
    // A machine that reports nothing is offline, which its icon already says.
    guard let report = detailsReport(name, now: now) else { return nil }
    guard report.probes.revision.isFresh(now: report.agent.now),
      let revision = report.probes.revision.value
    else {
      return
        fleet?.machines[name]?.sync?.preset.isNix == true
        ? "This machine doesn't report which commit built it. Rebuild it from a configuration that sets system.configurationRevision."
        : "This machine doesn't report which commit it has. Sync it once, with an up-to-date agent on it."
    }
    guard fleet?.repoPath != nil else {
      return "Add repo: to the fleet file to compare this machine with your checkout."
    }
    return driftErrors[revision.rev].map { "Can't compare with your checkout: \($0)" }
  }
  func start() {
    guard !started else { return }
    started = true
    Task { await sharing.refresh() }
    Task { await watchTailnet() }
    Task {
      await reload()
      await readPlugins()
      resumeJobs()
      Task {
        while !Task.isCancelled {
          if let fleet {
            await Poller.fetch(fleet)
            await poll()
          }
          try? await Task.sleep(for: .seconds(300))
        }
      }
      while !Task.isCancelled {
        await poll()
        try? await Task.sleep(for: .seconds(10))
        await reload()
      }
    }
  }
  private func reconcileTerminals(with fleet: Fleet?) {
    for (id, session) in terminals {
      let destination = fleet?.machines[id.name].flatMap {
        TerminalSession.command(machine: $0, name: id.name, user: id.user)
      }
      if destination == nil || session.destination != destination {
        if terminalID == id && focus == .terminal {
          focus = nil
          terminalUser = nil
        }
        session.transport.stop()
        terminals.removeValue(forKey: id)
      }
    }
  }
  func reload() async {
    let path = fleetPath
    let result = await Task.detached { () -> Result<Fleet, any Error> in
      Result { try Fleet.load(path: path) }
    }.value
    switch result {
    case .success(let new):
      reconcileTerminals(with: new)
      fleetProblem = nil
      isOnlyThisMac = false
      if context(for: new) != context(for: fleet) { invalidateCommitPage() }
      if new.machines != fleet?.machines || new.repo != fleet?.repo || new.branch != fleet?.branch {
        generation += 1
        observations = [:]
        health = [:]
        drift = [:]
        driftErrors = [:]
        checkout = nil
        history = nil
        historyError = nil
        changes = [:]
      }
      fleet = new
      if new.machines[selected] == nil { selected = new.order.first ?? "" }
    case .failure(let failure):
      let problem: FleetProblem =
        failure is Fleet.Missing ? .missing : .invalid(String(describing: failure))
      if fleetProblem != problem { fleetProblem = problem }
      // With no file there is still this Mac to show, and nothing to write until
      // there is more to say than that.
      if problem == .missing, fleet == nil {
        let only = Fleet.only(hostname: hostname)
        isOnlyThisMac = true
        fleet = only
        selected = only.order.first ?? ""
      }
    }
  }
  func poll(
    using fetch: (@Sendable (Fleet, [String: LiveReport]) async -> PollResult)? = nil
  ) async {
    guard !polling, let fleet else { return }
    polling = true
    defer { polling = false }
    let generation = generation
    let result: PollResult
    if let fetch {
      result = await fetch(fleet, observations)
    } else {
      result = await Poller.poll(
        fleet, known: observations,
        onHealth: { [weak self] health in
          await self?.publishHealth(health, generation: generation)
        }, comparison: { _, _, _ in PollResult() })
    }
    guard generation == self.generation else { return }
    for (name, var observation) in result.observations {
      if observation.report == nil {
        observation.report = observations[name]?.report
        observation.received = observations[name]?.received
        observation.readings = observations[name]?.readings
      }
      observations[name] = observation
    }
    health = result.health
    if fetch != nil {
      applyComparison(result)
    } else {
      refreshComparison()
    }
    updated = Date()
  }
  @discardableResult func refreshComparison(
    using compare:
      @escaping @Sendable (Fleet, [String: LiveReport], [String: LiveReport]) async -> PollResult =
      Poller.compare
  ) -> Task<Void, Never>? {
    guard !comparing, let fleet else { return nil }
    comparing = true
    let generation = generation
    let snapshot = observations
    return Task {
      defer { comparing = false }
      let result = await compare(fleet, snapshot, [:])
      guard generation == self.generation else { return }
      applyComparison(result)
    }
  }
  private func applyComparison(_ result: PollResult) {
    drift = result.drift
    driftErrors = result.driftErrors
    changes = result.changes
    checkout = result.checkout
    history = result.history
    historyError = result.historyError
  }
  private func publishHealth(_ result: [String: String], generation: Int) {
    guard generation == self.generation else { return }
    health = result
  }
  /// Opens the fleet file in a text editor, first creating one that lists
  /// this Mac if there is none.
  func editFleet() {
    editFleet(hostname: Deployment.hostname) { url in
      // A YAML file may have no application of its own.
      let editor =
        NSWorkspace.shared.urlForApplication(toOpen: url)
        ?? NSWorkspace.shared.urlForApplication(toOpen: .plainText)
      if let editor {
        NSWorkspace.shared.open(
          [url], withApplicationAt: editor, configuration: NSWorkspace.OpenConfiguration())
      } else {
        NSWorkspace.shared.open(url)
      }
    }
  }
  func editFleet(hostname: String, open: (URL) -> Void) {
    error = nil
    let url = URL(fileURLWithPath: fleetPath)
    do {
      if !FileManager.default.fileExists(atPath: url.path) {
        try FileManager.default.createDirectory(
          at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Fleet.starter(hostname: hostname).write(to: url, atomically: true, encoding: .utf8)
        Task { await reload() }
      }
      open(url)
    } catch { self.error = error.localizedDescription }
  }
  /// What a rebuild on another machine does to its record: kept from before it
  /// starts until it is known to have ended.
  private func observer(_ name: String, _ job: Job) -> Remote.Observer {
    let store = store
    let fleet = fleetPath
    let action = job.action
    let before = job.generationBefore
    return Remote.Observer(
      began: { remote in
        store.add(
          JobStore.Record(
            fleet: fleet, machine: name, action: action, job: remote, generationBefore: before))
        Task { @MainActor in job.remote = remote }
      },
      ended: { remote in
        store.remove(remote)
        Task { @MainActor in if job.remote == remote { job.remote = nil } }
      })
  }
  /// Keeps the job's log and result up to date while `work` runs.
  private func track(_ job: Job, work: () async throws -> Void) async {
    let logUpdates = Task {
      while job.running {
        job.text = job.output.text
        job.trace = job.output.trace
        if job.signIn != job.output.signIn { job.signIn = job.output.signIn }
        try? await Task.sleep(for: .milliseconds(200))
      }
    }
    do {
      try await work()
      job.result = "Succeeded"
    } catch {
      job.result = String(describing: error)
    }
    job.running = false
    job.ended = .now
    logUpdates.cancel()
    job.signIn = nil
    job.output.finish()
    job.text = job.output.text
    job.trace = job.output.trace
  }
  /// Says that a job ended, once nothing else waits to be done for it: the
  /// first time, macOS asks whether Menagerie may, and that can stay unanswered.
  private func notify(_ name: String, _ job: Job) async {
    // A job left running as the app quits has not finished.
    guard !job.cancel.isLeaving else { return }
    let failure = job.result == "Succeeded" ? nil : job.result
    await notifications.completed(machine: name, action: job.action, failure: failure)
  }
  @discardableResult func deploy(
    _ name: String, action: Deployment.Action, looked: Bool = false,
    run: (@Sendable ([DeploymentStep], Cancellation, OutputBuffer) async throws -> Void)? = nil
  ) -> Task<Void, Never>? {
    guard let fleet, jobs[name]?.running != true else { return nil }
    error = nil
    // One of the owner's plugins runs as it is now, or not at all: it may have
    // been turned off or edited since the list was read.
    if !looked, usesOwnPlugin(name) {
      return Task {
        await readPlugins()
        guard let started = deploy(name, action: action, looked: true, run: run) else {
          // Nothing to follow: `error` says why.
          if focus == .sync, jobs[name] == nil { focus = nil }
          return
        }
        await started.value
      }
    }
    // A rebuild already running there is followed, not started over.
    if let record = record(for: name) {
      selected = name
      return follow(record)
    }
    let steps: [DeploymentStep]
    do { steps = try Deployment.plan(action, fleet: fleet, name: name, plugins: syncPlugins) } catch
    {
      // A plugin that is there and cannot sync says why.
      let own = plugins.first { $0.id == fleet.machines[name]?.sync?.preset.rawValue }
      self.error =
        own.flatMap { own in own.info.on ? own.info.problem.map { "\(own.id): \($0)" } : nil }
        ?? String(describing: error)
      return nil
    }
    // Only local rebuilds need a checkout reserved for the whole job.
    let local = steps.last?.remote == nil
    if local {
      guard !resolvingCheckout else { return nil }
      resolvingCheckout = true
    }
    selected = name
    let job = Job(action: action)
    job.generationBefore = runningGeneration(name)
    jobs[name] = job
    let observer = observer(name, job)
    let run =
      run
      ?? { steps, cancellation, buffer in
        try await Task.detached {
          try Deployment.run(
            steps, cancel: cancellation, remote: observer, signIn: { buffer.signIn = $0 },
            stamped: { buffer.append(line: $0, at: $1) }, output: { buffer.append($0) })
        }.value
      }
    return Task {
      var paths: Set<String> = []
      await track(job) {
        if local {
          defer { resolvingCheckout = false }
          guard let claimed = await claim(steps.flatMap(\.checkouts), cancel: job.cancel) else {
            throw FleetError(error ?? "Checkout unavailable")
          }
          paths = claimed
        }
        try await run(steps, job.cancel, job.output)
      }
      mutatingCheckouts.subtract(paths)
      await poll()
      keepTrace(name, job)
      await notify(name, job)
    }
  }
  /// Saves a finished job's trace, with the generation a successful build
  /// made: a new one the poll after it has just reported. A build that made
  /// none, or that started before the machine reported a generation, names none.
  private func keepTrace(_ name: String, _ job: Job) {
    guard !job.cancel.isLeaving, !job.running, let start = job.trace.start else { return }
    let failure = job.result == "Succeeded" ? nil : job.result
    var generation = failure == nil ? runningGeneration(name) : nil
    if case .rollback = job.action { generation = nil }
    if job.generationBefore == nil || generation == job.generationBefore { generation = nil }
    traceStore.add(
      TraceStore.Record(
        id: UUID(), fleet: fleetPath, machine: name, action: job.action, failure: failure,
        generation: generation, start: start,
        duration: job.trace.duration(at: start)),
      trace: job.trace)
    traceRecords = traceStore.records
  }
  /// The record of a rebuild on `name` that can still be followed: the machine
  /// is in the fleet, at the destination the rebuild was started on.
  private func record(for name: String) -> JobStore.Record? {
    store.records(fleet: fleetPath).first {
      $0.machine == name && fleet?.machines[name]?.ssh == $0.job.ssh
    }
  }
  /// Follows the rebuilds that were running on other machines when the app
  /// last quit, and forgets those whose machine is no longer in the fleet.
  func resumeJobs() {
    for saved in store.records(fleet: fleetPath) {
      if record(for: saved.machine) == saved {
        if jobs[saved.machine]?.running != true { follow(saved) }
      } else {
        store.remove(saved.job)
      }
    }
  }
  /// Follows a rebuild on another machine to its end; tests put their own here.
  var following:
    @Sendable (RemoteJob, Cancellation, OutputBuffer, Remote.Observer) async throws -> Void = {
      remote, cancellation, buffer, observer in
      try await Task.detached {
        try Remote.follow(
          remote, shell: Remote.ssh(remote.ssh), timeout: Deployment.rebuildTimeout,
          cancel: cancellation, observer: observer, signIn: { buffer.signIn = $0 },
          stamped: { buffer.append(line: $0, at: $1) }, output: { buffer.append($0) })
      }.value
    }
  /// Shows a rebuild already running on another machine as that machine's job.
  @discardableResult func follow(_ record: JobStore.Record) -> Task<Void, Never> {
    let name = record.machine
    let job = Job(action: record.action)
    job.remote = record.job
    job.generationBefore = record.generationBefore
    job.append("▸ Following the \(record.action.noun) already running on \(name)\n")
    jobs[name] = job
    let observer = observer(name, job)
    let following = following
    return Task {
      await track(job) { try await following(record.job, job.cancel, job.output, observer) }
      await poll()
      keepTrace(name, job)
      await notify(name, job)
    }
  }
  func loadChanges() {
    loadChanges(using: { repo in try await Task.detached { try Commit.changes(repo: repo) }.value })
  }
  @discardableResult func loadChanges(
    using load: @escaping @Sendable (String) async throws -> [Change]
  ) -> Task<Void, Never>? {
    guard let captured = context(for: fleet) else { return nil }
    invalidateCommitPage()
    commitContext = captured
    let token = commitGeneration
    isCommitSheetPresented = true
    commitNote = "Loading changes…"
    loadingChanges = true
    return Task {
      defer { if token == commitGeneration { loadingChanges = false } }
      do {
        let loaded = try await load(captured.repo)
        guard token == commitGeneration && captured == context(for: fleet) else { return }
        files = loaded
        included = Set(loaded.map(\.path))
        message = Commit.template(loaded)
        commitNote = ""
      } catch {
        if token == commitGeneration { commitNote = String(describing: error) }
      }
    }
  }
  func draft() {
    draft(using: { command, repo, files in
      try await Task.detached {
        let input = try Commit.draftInput(repo: repo, changes: files)
        return (try Commit.draft(command: command, repo: repo, input: input.text), input.withheld)
      }.value
    })
  }
  @discardableResult func draft(
    using run: @escaping @Sendable (String, String, [Change]) async throws -> (String, [String])
  ) -> Task<Void, Never>? {
    guard let captured = commitContext, captured == context(for: fleet),
      let command = captured.draftCommand, !drafting, !loadingChanges
    else { return nil }
    drafting = true
    let token = commitGeneration
    let selection = included
    let original = files
    let before = message
    let chosen = files.filter { selection.contains($0.path) }
    return Task {
      defer { if token == commitGeneration { drafting = false } }
      do {
        let result = try await run(command, captured.repo, chosen)
        guard token == commitGeneration, captured == context(for: fleet), selection == included,
          original == files, before == message
        else { return }
        message = result.0
        commitNote =
          result.1.isEmpty ? "" : "Withheld secret files: " + result.1.joined(separator: ", ")
      } catch { if token == commitGeneration { commitNote = String(describing: error) } }
    }
  }
  /// Commits and pushes the chosen files, then closes the sheet; a failure
  /// stays in the sheet to read.
  @discardableResult func commit() -> Task<Void, Never>? {
    guard let captured = commitContext, captured == context(for: fleet), !committing,
      !loadingChanges, !resolvingCheckout
    else { return nil }
    let repo = captured.repo
    let branch = captured.branch
    error = nil
    resolvingCheckout = true
    committing = true
    let paths = files.filter { included.contains($0.path) }.map(\.path)
    let message = message
    let token = commitGeneration
    return Task {
      var checkoutPaths: Set<String> = []
      do {
        guard let claimed = await claim([repo]) else {
          resolvingCheckout = false
          throw FleetError(error ?? "Checkout unavailable")
        }
        checkoutPaths = claimed
        resolvingCheckout = false
        _ = try await Task.detached {
          try Commit.commitAndPush(repo: repo, branch: branch, paths: paths, message: message)
        }.value
        // The next open loads the page afresh; clearing it now would flash an
        // empty page as the sheet slides away.
        if token == commitGeneration { isCommitSheetPresented = false }
      } catch { if token == commitGeneration { commitNote = String(describing: error) } }
      committing = false
      mutatingCheckouts.subtract(checkoutPaths)
      await poll()
    }
  }
}
