import FleetKit
import ScreenKit
import SwiftUI

/// One machine: its build in the title, a job if one runs, load and resources,
/// services, and the top of its history. The bar at the bottom opens its disk,
/// history and screen, with Sync apart from them; the drift is at the top.
struct MachineDetail: View {
  @Environment(FleetStore.self) private var store
  var name: String
  @State private var log: SyncJob?
  @State private var disk: DiskRoute?
  @State private var screen: ScreenConnection?
  /// The screen the machine shares, once it has answered there.
  @State private var shared: SharedScreen?
  var body: some View {
    if let machine = store.fleet.machines[name] {
      let status = store.status(name)
      let report = store.report(name)
      ScrollView {
        VStack(spacing: 12) {
          if let job = store.jobs[name] {
            JobBanner(job: job) { log = job }
          }
          if status == .offline {
            OfflineNote(received: store.snapshot.reports[name]?.received)
          } else if let report {
            LoadSection(report: report).card()
            ResourceGrid(report: report, openDisk: meterAction).card()
          }
          if !machine.services.isEmpty {
            ServiceSection(name: name, services: machine.services)
          }
          if let lines = store.reports[name]?.readingLines(), !lines.isEmpty {
            ReadingSection(lines: lines)
          }
          ForEach(store.offers(on: name), id: \.plugin.id) { ChoiceSection(offer: $0) }
          if machine.sync != nil {
            // A job's banner asks for its own.
            if store.signIn != nil, store.jobs[name]?.signIn == nil {
              SignInRow().card()
            }
            HistoryCard(name: name)
          }
        }
        .padding(.horizontal, 16).padding(.bottom, 24)
        .animation(.default, value: store.jobs[name]?.state)
      }
      .background(Palette.background)
      .navigationTitle(name)
      .navigationSubtitle(machineToolbarSubtitle(machine, report: report))
      .toolbar {
        if machine.sync != nil {
          ToolbarItem(placement: .topBarTrailing) {
            DriftLabel(status: status).padding(.horizontal, 4)
          }
          .sharedBackgroundVisibility(.hidden)
        }
        MachineBar(
          name: name, status: status, openDisk: openDisk,
          openScreen: shared.map { shared in
            {
              screen = ScreenConnection(
                machine: name, address: shared.address, account: shared.account)
            }
          },
          sync: { log = store.run(.sync, on: name) })
      }
      .sheet(item: $log) { SyncLog(job: $0) }
      .sheet(item: $disk) { route in NavigationStack { DiskScreen(name: route.machine) } }
      .fullScreenCover(item: $screen) { ScreenView(screen: $0) }
      .task(id: status.online) {
        guard status.online || machine.agent == nil else { return }
        shared = await store.sharedScreen(name)
      }
    }
  }
  /// The Disk meter opens what the bar's Disk does.
  private var meterAction: (() -> Void)? { store.canShowDisk(name) ? { openDisk() } : nil }
  private func openDisk() { disk = DiskRoute(machine: name) }
}
