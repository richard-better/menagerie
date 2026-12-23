import FleetKit
import SwiftUI
import UniformTypeIdentifiers

/// The fleet, one card per machine in the fleet file's order. Tapping a card
/// opens the machine; tapping a service opens the service.
struct FleetList: View {
  @Environment(FleetStore.self) private var store
  @Environment(\.scenePhase) private var phase
  @State private var path = NavigationPath()
  @State private var choosing = false
  @State private var pairing: PairingScreen.Step?
  @State private var about = false
  var body: some View {
    NavigationStack(path: $path) {
      Group {
        if store.source == .none {
          Welcome(
            pair: { pairing = .scan }, open: { choosing = true }, demo: store.useDemo)
        } else {
          machines
        }
      }
      .background(Palette.background)
      .navigationTitle("Fleet")
      .navigationDestination(for: String.self) { MachineDetail(name: $0) }
      .navigationDestination(for: HistoryRoute.self) { HistoryScreen(name: $0.machine) }
      .toolbar {
        if store.source == .demo {
          ToolbarItem(placement: .topBarLeading) {
            Button("Exit Demo") { store.leaveDemo() }
          }
        }
        ToolbarItem(placement: .topBarTrailing) {
          // Before there is a fleet, Welcome has everything else.
          if store.source == .none { aboutButton } else { menu }
        }
      }
    }
    .fileImporter(isPresented: $choosing, allowedContentTypes: [.yaml, .plainText, .data]) {
      if case .success(let url) = $0 { store.open(url) }
    }
    .sheet(item: $pairing) { PairingScreen(step: $0) }
    .sheet(isPresented: $about) { AboutScreen() }
    .task(id: phase == .background) {
      // Agents report every few seconds; poll on the same beat while in view. A
      // screenshot or Control Center only makes the app inactive.
      guard phase != .background else { return }
      // The connection a history was read over does not outlive the background.
      await store.refresh(force: store.historyProblem != nil)
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(5))
        await store.refresh()
      }
    }
    .onOpenURL { url in
      // menagerie://pair, from a Mac's code in the Camera app.
      if let invitation = PairingInvitation(url) { pairing = .confirm(invitation) }
    }
  }
  private var machines: some View {
    ScrollView {
      LazyVStack(spacing: 12) {
        if let problem = store.fleetProblem {
          FleetProblem(text: problem)
        }
        if store.signIn != nil {
          SignInRow().card()
        }
        ForEach(store.fleet.order, id: \.self) { name in
          MachineCard(name: name) { path.append(name) }
        }
        ForEach(store.ownOffers, id: \.plugin.id) { OwnChoiceCard(offer: $0) }
        ForEach(store.unansweredChoices, id: \.plugin.id) { choice in
          VStack(alignment: .leading, spacing: 2) {
            Text(choice.plugin.definition.title).font(.headline).foregroundStyle(Palette.ink)
            ChoiceProblem(text: choice.problem)
          }
          .card()
        }
      }
      .padding(.horizontal, 16).padding(.bottom, 24)
    }
    // SwiftUI cancels this when the list changes under it; the refresh goes on.
    .refreshable { await Task { await store.refresh(force: true) }.value }
  }
  private var menu: some View {
    Menu("Fleet", systemImage: "ellipsis") {
      Section(store.pairedMac.map { "Paired with \($0)" } ?? "") {
        Button("Pair with Mac…", systemImage: "qrcode.viewfinder") { pairing = .scan }
        Button("Open Fleet File…", systemImage: "doc") { choosing = true }
      }
      if store.source != .demo {
        Button("Show the Demo", systemImage: "sparkles") { store.useDemo() }
      }
      Button("Forget Host Keys", systemImage: "key") { HostKeys.forgetAll() }
      Section { aboutButton }
    }
  }
  private var aboutButton: some View {
    Button("About Menagerie", systemImage: "info.circle") { about = true }
  }
}
