import MenagerieCore
import SwiftUI

/// The fleet window: the machines in a column down the left, the selected
/// machine in the panel beside it, pointed at by its notch. A focused view
/// (history, terminal or a sync's log) hides the column until Back.
struct FleetView: View {
  @Bindable var model: Model
  @Environment(\.openWindow) private var openWindow
  /// The app's appearance, which the window returns to after a dark focused view.
  @State private var appScheme: ColorScheme = .light
  @State private var compact = false
  /// How far the toolbar's title sits into the detail; content lines up with it.
  static let titleInset: CGFloat = 20
  private var columnWidth: CGFloat { model.singleMachine ? 232 : 150 }
  var body: some View {
    NavigationSplitView(columnVisibility: columnVisibility) {
      MachineColumn(model: model)
        .frame(minWidth: columnWidth)
        .navigationSplitViewColumnWidth(min: columnWidth, ideal: columnWidth, max: columnWidth)
        .toolbar(removing: .sidebarToggle)
        .background(SeamlessSplit(width: columnWidth))
    } detail: {
      content
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Up under the toolbar, but not under the column.
        .background(Palette.panel.ignoresSafeArea(edges: .top))
        // The toolbar has no background of its own, so what scrolls up under
        // it would show through its title; this covers that strip.
        .overlay(alignment: .top) {
          Color.clear.frame(maxWidth: .infinity).frame(height: 0)
            .background(
              (isDark ? Color(nsColor: TerminalGridView.background) : Palette.panel)
                .ignoresSafeArea(edges: .top)
            )
            .allowsHitTesting(false)
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .foregroundStyle(Palette.ink)
        .onGeometryChange(for: Bool.self) {
          $0.size.width < 600
        } action: {
          compact = $0
        }
        .navigationTitle(title)
        .navigationSubtitle(subtitle)
        .toolbar {
          MachineToolbar(
            model: model, compact: compact, openTerminal: openTerminal,
            openTerminalWindow: openTerminalWindow)
        }
    }
    .navigationSplitViewStyle(.balanced)
    .id(model.singleMachine)
    // The terminal and the log run dark up to the top of the window, so the
    // window, toolbar included, turns dark with them.
    // Back to the app's own scheme by name: nil would leave the window dark.
    .preferredColorScheme(isDark ? .dark : appScheme)
    .onReceive(NSApp.publisher(for: \.effectiveAppearance)) {
      appScheme = $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .dark : .light
    }
    .animation(.snappy, value: model.focus)
    .background(Palette.background)
    .frame(minWidth: 680, minHeight: 520)
    .sheet(isPresented: $model.isCommitSheetPresented) { CommitSheet(model: model) }
    .confirmationDialog(
      confirmation.title, isPresented: $model.isConfirmingDeploy, titleVisibility: .visible
    ) {
      Button(model.deployRequest?.action.title ?? "", action: model.confirmDeploy)
    } message: {
      Text(confirmation.message)
    }
  }
  /// What a rollback or switch from the history will do, before it does it.
  private var confirmation: (title: String, message: String) {
    guard let request = model.deployRequest else { return ("", "") }
    let name = request.machine
    func describe(_ hash: String) -> String {
      let subject = model.history?.commits.first { $0.hash == hash }?.subject
      return hash.prefix(7) + (subject.map { " “\($0)”" } ?? "")
    }
    switch request.action {
    case .sync:
      return ("Sync \(name)?", "")
    case .rollback(let number):
      let rev = model.generations(name).last { $0.number == number }?.rev
      return (
        "Roll back \(name) to generation \(number)?",
        "It switches back to what \(rev.map(describe) ?? "an earlier commit") built, without building anything. Sync to return to the latest."
      )
    case .build(let commit):
      return (
        "Switch \(name) to \(commit.prefix(7))?",
        "It builds \(describe(commit)) and switches to it. Sync to return to the latest."
      )
    }
  }
  /// The column shows when there is a choice of machines and no focused view.
  private var columnVisibility: Binding<NavigationSplitViewVisibility> {
    Binding {
      model.focus == nil && model.fleet?.machines.isEmpty == false ? .all : .detailOnly
    } set: { _ in
    }
  }
  @ViewBuilder private var content: some View {
    switch model.focus {
    case .mesh:
      if let fleet = model.fleet { MeshView(model: model, fleet: fleet).id(fleet.order) }
    case .inputs:
      if let fleet = model.fleet, let repo = fleet.repoPath {
        FlakePanel(model: model, state: model.flakes, repo: repo, branch: fleet.branch)
          .id([repo, fleet.branch]).transition(.opacity)
      } else {
        Text("Add a repo to your fleet file.").padding()
      }
    case .builds:
      BuildHistory(model: model).padding(.horizontal, Self.titleInset).padding(.vertical, 12)
    case .inputGraph:
      if let repo = model.fleet?.repoPath {
        NixRead(
          title: "Reading flake.lock", failureTitle: "Couldn’t read flake.lock",
          read: { _ in try FlakeGraph(FlakeLock.read(repo)) }
        ) {
          InputGraph(graph: $0)
        }.id(repo).padding(.horizontal, Self.titleInset).padding(.vertical, 12)
      } else {
        Text("Add a repo to your fleet file.").padding()
      }
    case .generations, .store, .plan, .options:
      if let profile = model.nixProfile, let fleet = model.fleet, let focus = model.focus {
        inspection(focus, fleet: fleet, profile: profile).id(profile)
          .padding(.horizontal, Self.titleInset).padding(.vertical, 10)
      } else {
        ContentUnavailableView("Nix Profile Unavailable", systemImage: "shippingbox")
      }
    case .history:
      HistoryPanel(model: model).padding(.horizontal, Self.titleInset)
        .transition(.opacity)
    case .terminal:
      PanelTerminal(model: model, target: model.terminalID).id(model.terminalID).transition(
        .opacity)
    case .sync:
      if model.showsTrace, let job = model.jobs[model.selected] {
        TraceView(trace: job.trace).id(ObjectIdentifier(job)).transition(.opacity)
      } else {
        SyncLog(job: model.jobs[model.selected]).transition(.opacity)
      }
    case .disk:
      DiskPanel(model: model).padding(.horizontal, Self.titleInset).transition(.opacity)
    case .trace(let id):
      if let opened = model.openedTrace, opened.record.id == id {
        TraceView(trace: opened.trace).id(id).transition(.opacity)
      }
    case nil:
      ScrollView {
        MachineDetails(model: model)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, Self.titleInset).padding(.vertical, Metrics.panelPadding)
      }
      .defaultScrollAnchor(.top).id(model.selected)
      .transition(.opacity)
      .animation(.easeOut(duration: 0.15), value: model.selected)
    }
  }
  @ViewBuilder private func inspection(_ focus: Model.Focus, fleet: Fleet, profile: NixProfile)
    -> some View
  {
    let name = model.selected
    switch focus {
    case .generations: GenerationPanel(profile: profile)
    case .store:
      NixRead(
        title: "Reading the store and checking roots", failureTitle: "Couldn’t read the Nix store",
        read: { try profile.store(cancel: $0) },
        content: { StorePanel(store: $0) })
    case .options:
      NixRead(
        title: "Evaluating options", failureTitle: "Couldn’t evaluate options",
        read: { cancel in
          let eval = try NixEvaluation(fleet: fleet, name: name, cancel: cancel)
          return (eval.commit, try eval.options(cancel: cancel))
        }, content: { OptionsPanel(commit: $0.0, options: $0.1) })
    case .plan:
      NixRead(
        title: "Checking builds and binary caches", failureTitle: "Couldn’t preview sync",
        read: { cancel in
          try NixEvaluation(fleet: fleet, name: name, cancel: cancel).plan(cancel: cancel)
        },
        content: { plan in
          BuildPlanPanel(plan: plan).toolbar {
            ToolbarItem(placement: .primaryAction) {
              Button("Sync", action: model.syncSelected).buttonStyle(.glassProminent).tint(
                Palette.tint
              )
              .disabled(!model.canDeploySelected || model.history?.head != plan.commit)
              .help("Sync the current checkout. Refresh the preview if the commit has changed.")
            }
          }
        })
    default: EmptyView()
    }
  }
  private var isDark: Bool { model.focus == .terminal || model.focus == .sync }
  private var title: String {
    switch model.focus {
    case .mesh: "Mesh"
    case .inputs: "Flake Updates"
    case .history: "History"
    case .generations: "Nix Generations"
    case .store: "Nix Store"
    case .builds: "Build History"
    case .inputGraph: "Flake Inputs"
    case .plan: "Sync Preview"
    case .options: "Configuration Options"
    case .disk: "Disk"
    case .terminal: model.terminalID.title(in: model.fleet)
    case .sync: model.jobs[model.selected]?.action.title ?? "Sync"
    case .trace: model.openedTrace?.record.action.title ?? "Trace"
    case nil: model.singleMachine ? "" : (model.selected.isEmpty ? "Menagerie" : model.selected)
    }
  }
  private var subtitle: String {
    if model.focus == .mesh { return "Preview · Simulated routes" }
    if model.focus == .sync, let job = model.jobs[model.selected] {
      return "\(model.selected) · \(JobState.words(job))"
    }
    if case .trace = model.focus, let record = model.openedTrace?.record {
      return traceSubtitle(record)
    }
    if model.focus == .disk, let report = model.disks[model.selected]?.report,
      let scan = report.last
    {
      return "\(model.selected) · \(diskScanText(scan, report: report))"
    }
    if model.focus == .inputs, let fleet = model.fleet, let repo = fleet.repoPath {
      return URL(fileURLWithPath: repo).lastPathComponent + " · " + fleet.branch
    }
    if model.focus == .terminal { return model.isRemote ? "SSH" : "Terminal" }
    if model.focus != nil { return model.selected }
    guard let machine = model.fleet?.machines[model.selected] else { return "" }
    if model.singleMachine { return "" }
    let report = model.detailsReport(model.selected)
    if model.fleet?.repoPath == nil { return machineToolbarSubtitle(machine, report: report) }
    return machineSubtitle(machine, uptime: report?.probes.system.value?.uptimeS)
  }
  /// Which run a saved trace is of: the machine, the generation it built, and when.
  private func traceSubtitle(_ record: TraceStore.Record) -> String {
    var parts = [record.machine]
    if let generation = record.generation { parts.append("generation \(generation)") }
    parts.append(record.start.formatted(date: .abbreviated, time: .shortened))
    if record.failure != nil { parts.append("failed") }
    return parts.joined(separator: " · ")
  }
  /// The terminal in focus, or its own window when it already has one.
  private func openTerminal(_ user: String?) {
    let id = TerminalID(model.selected, user: user)
    if model.detachedTerminals.contains(id) {
      openWindow(id: TerminalWindow.id, value: id)
    } else if model.canOpenTerminal {
      model.terminalUser = user
      model.focus = .terminal
    }
  }
  private func openTerminalWindow() {
    let name = model.focus == .terminal ? model.terminalID : TerminalID(model.selected)
    guard model.canOpenTerminal else { return }
    // Out of the panel first: the shell's view lives in one window at a time.
    if model.focus == .terminal { model.focus = nil }
    Task { @MainActor in openWindow(id: TerminalWindow.id, value: name) }
  }
}
