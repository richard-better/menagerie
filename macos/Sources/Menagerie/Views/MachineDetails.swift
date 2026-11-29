import MenagerieCore
import SwiftUI

/// The selected machine: its latest sync, load, resources, services and checkout.
struct MachineDetails: View {
  @Bindable var model: Model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var body: some View {
    VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
      if let error = model.error {
        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.amber)
          .textSelection(.enabled)
      }
      if let machine = model.fleet?.machines[model.selected] {
        let report = model.detailsReport(model.selected)
        if let job = model.jobs[model.selected] {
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
          MachineVitals(report: report)
        } else {
          ContentUnavailableView(
            "No Agent Report", systemImage: "network.slash",
            description: Text(
              model.observations[model.selected]?.error ?? "This machine does not run an agent."))
        }
        if !machine.services.isEmpty {
          Divider()
          ServiceList(services: machine.services) { model.health["\(model.selected)/\($0)"] }
        }
        // A checkout that matches its remote needs no words.
        if let checkout = model.checkout,
          checkout.dirty || checkout.counts.ahead + checkout.counts.behind > 0
        {
          CheckoutStatus(checkout: checkout, commit: model.loadChanges)
        }
      } else {
        ContentUnavailableView {
          Label("Add Your Machines", systemImage: "desktopcomputer")
        } description: {
          Text("List your machines in the fleet file to watch and sync them here.")
        } actions: {
          Button("Edit Fleet File…", action: model.editFleet).buttonStyle(.glassProminent)
            .tint(Palette.tint)
        }
      }
    }
    .animation(.snappy, value: model.jobs[model.selected].map(ObjectIdentifier.init))
  }
}
