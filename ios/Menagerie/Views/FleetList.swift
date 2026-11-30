import SwiftUI

/// The fleet, one card per machine in the fleet file's order. Tapping a card
/// opens the machine; tapping a service opens the service.
struct FleetList: View {
  @Environment(FleetStore.self) private var store
  @State private var path = NavigationPath()
  var body: some View {
    NavigationStack(path: $path) {
      ScrollView {
        LazyVStack(spacing: 12) {
          ForEach(store.fleet.order, id: \.self) { name in
            MachineCard(name: name) { path.append(name) }
          }
        }
        .padding(.horizontal, 16).padding(.bottom, 24)
      }
      .background(Palette.background)
      .navigationTitle("Fleet")
      .navigationDestination(for: String.self) { MachineDetail(name: $0) }
      .navigationDestination(for: HistoryRoute.self) { HistoryScreen(name: $0.machine) }
      .refreshable { store.refresh() }
    }
    .task {
      // Agents report every few seconds; the demo's move on the same beat.
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(5))
        store.refresh()
      }
    }
    .onOpenURL { url in
      // menagerie://machine/<name>, from the widget.
      guard url.scheme == "menagerie", url.host() == "machine" else { return }
      let name = url.lastPathComponent
      if store.fleet.machines[name] != nil { path = NavigationPath([name]) }
    }
  }
}
