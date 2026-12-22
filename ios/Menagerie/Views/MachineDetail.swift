import FleetKit
import SwiftUI

/// One machine: its build in the title, a job if one runs, load and resources,
/// services, and the top of its history. Sync sits in the toolbar beside the
/// drift it fixes.
struct MachineDetail: View {
  @Environment(FleetStore.self) private var store
  var name: String
  @State private var log: SyncJob?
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
            ResourceGrid(
              report: report, disk: store.canShowDisk(name) ? DiskRoute(machine: name) : nil
            )
            .card()
          }
          if !machine.services.isEmpty {
            ServiceSection(name: name, services: machine.services)
          }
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
        if store.canSync(name) {
          ToolbarItem(placement: .topBarTrailing) {
            SyncButton(name: name, status: status) { log = store.run(.sync, on: name) }
          }
        }
      }
      .sheet(item: $log) { SyncLog(job: $0) }
    }
  }
}
