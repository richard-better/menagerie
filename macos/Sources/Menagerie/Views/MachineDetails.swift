import MenagerieCore
import SwiftUI

/// The selected machine: its latest sync, load, resources, services and checkout.
struct MachineDetails: View {
  @Bindable var model: Model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var body: some View {
    VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
      FleetNotes(model: model)
      if let machine = model.fleet?.machines[model.selected] {
        let report = model.detailsReport(model.selected)
        // The Sync button shows one that runs, and the drift that goes away one
        // that worked: only what needs a person takes room here.
        if let job = model.jobs[model.selected], job.signIn != nil || JobState.failed(job) {
          JobBanner(job: job) {
            model.focus = .sync
          } dismiss: {
            model.dismissJob(model.selected)
          }
          .id(ObjectIdentifier(job))
          .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        }
        if let note = model.comparisonNote(model.selected) {
          Label(note, systemImage: "info.circle").font(.callout).foregroundStyle(Palette.amber)
            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
        if let report {
          if model.singleMachine {
            LoadSection(report: report, chartHeight: 170)
          } else {
            MachineVitals(report: report, showDisk: model.showDisk)
          }
        } else if machine.agent == nil, let peer = model.discoveredPeer(machine) {
          TailnetRow(model: model, peer: peer, detail: true)
        } else {
          ContentUnavailableView {
            if model.canStartAgent {
              Label("See How This Mac Is Doing", systemImage: "gauge.with.dots.needle.33percent")
            } else {
              Label("No Agent Report", systemImage: "network.slash")
            }
          } description: {
            Text(
              model.canStartAgent
                ? "A small agent reads its load, memory and disk in the background. Other devices can read it only if you share it in Settings."
                : model.observations[model.selected]?.error
                  ?? "This machine does not run an agent.")
          } actions: {
            if model.canStartAgent {
              Button("Run the Agent") { Task { await model.startAgent() } }
                .buttonStyle(.glassProminent).tint(Palette.tint)
            }
          }
          .frame(maxWidth: .infinity)
        }
        #if MENAGERIE_MESH
          if let mesh = model.mesh {
            Divider()
            HStack(spacing: 10) {
              Image(systemName: "network").font(.system(size: 16)).frame(width: 20)
              VStack(alignment: .leading, spacing: 3) {
                Text("Internet exit").font(Metrics.heading)
                Text("Simulated route").font(.callout).foregroundStyle(Palette.muted)
              }
              Spacer()
              let name = model.selected
              MeshRoutePicker(mesh: mesh, name: name) {
                model.mesh?.select($0, for: name, releasing: $1)
              }
            }
            if model.selected == mesh.host && !mesh.vpnExits.isEmpty {
              VStack(alignment: .leading, spacing: 8) {
                Text("Hosted VPN exits").font(.callout.weight(.medium)).foregroundStyle(
                  Palette.muted
                )
                .padding(.leading, 30)
                ForEach(mesh.vpnExits, id: \.self) { route in
                  HStack(spacing: 10) {
                    Image(systemName: "shield.lefthalf.filled").font(.system(size: 16)).frame(
                      width: 20)
                    Text(route.title)
                    Spacer()
                    Text(mesh.sharing(route).formatted()).foregroundStyle(Palette.muted)
                      .multilineTextAlignment(.trailing)
                  }
                }
              }
            }
          }
        #endif
        ConfigurationSection(model: model)
        if !machine.services.isEmpty {
          Divider()
          ServiceList(services: machine.services) { model.health["\(model.selected)/\($0)"] }
        }
        if let lines = model.observations[model.selected]?.readingLines(), !lines.isEmpty {
          Divider()
          ReadingList(lines: lines)
        }
        ChoiceSections(model: model)
        if let checkout = model.checkoutNotice {
          CheckoutStatus(checkout: checkout, commit: model.loadChanges)
        }
      } else {
        FleetSetup(model: model)
      }
    }
    .task(id: [model.selected] + model.choicePlugins.map(\.id)) { await model.readChoices() }
    .animation(.snappy, value: model.jobs[model.selected]?.running)
    .animation(.snappy, value: model.jobs[model.selected]?.signIn)
  }
}
