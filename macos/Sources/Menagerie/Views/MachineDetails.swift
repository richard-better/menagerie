import MenagerieCore
import SwiftUI

/// The selected machine: identity, actions, load, resources and services.
struct MachineDetails: View {
  @Bindable var model: Model
  @State private var hours = 24
  @Environment(\.openWindow) private var openWindow
  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      if let machine = model.fleet?.machines[model.selected] {
        HStack(alignment: .top) {
          VStack(alignment: .leading, spacing: 8) {
            Text(model.selected).font(.title2).fontWeight(.semibold).textSelection(.enabled)
            Text(machine.role ?? "").foregroundStyle(Palette.muted)
            Text(
              machineSubtitle(
                machine,
                uptime: model.detailsReport(model.selected)?.probes.system.value?.uptimeS)
            )
            .font(.caption).foregroundStyle(Palette.muted)
          }
          Spacer()
          VStack(alignment: .trailing, spacing: 8) {
            // Only drift is worth words: online shows as the badge, in sync as nothing.
            if model.status(model.selected).needsSync {
              Text(model.status(model.selected).label).font(.title).monospacedDigit()
                .foregroundStyle(Palette.amber)
            }
            if let report = model.detailsReport(model.selected),
              report.probes.revision.isFresh(now: report.agent.now),
              let revision = report.probes.revision.value
            {
              Text(
                (revision.generation.map { "generation \($0) · " } ?? "") + revision.rev.prefix(7)
              )
              .font(.caption.monospaced()).foregroundStyle(Palette.muted).textSelection(.enabled)
            }
          }
        }.fixedSize(horizontal: false, vertical: true)
        GlassEffectContainer {
          HStack(spacing: 8) {
            Toggle("Changes", systemImage: "arrow.triangle.branch", isOn: $model.showsChanges)
              .help("Commits this machine is missing")
            Button("Terminal", systemImage: "terminal", action: openTerminal)
              .disabled(!model.canOpenTerminal)
            Toggle("Log", systemImage: "text.alignleft", isOn: $model.showsLog)
              .help("Output of the last sync")
            Spacer()
            Button(
              "Sync", systemImage: "arrow.trianglehead.2.clockwise", action: model.syncSelected
            )
            .buttonStyle(.glassProminent).tint(Palette.tint).disabled(!model.canDeploySelected)
            .help("Build and switch to your checkout")
            Menu("More", systemImage: "ellipsis") {
              Button("Roll Back…", systemImage: "arrow.uturn.backward") {
                model.requestRollback(model.selected)
              }
            }
            .labelStyle(.iconOnly).menuStyle(.button).menuIndicator(.hidden).fixedSize()
            .disabled(machine.sync == nil)
          }
          .toggleStyle(.button).buttonStyle(.glass).controlSize(.large)
          // Neutral glass; only Sync carries the sage tint.
          .tint(nil)
        }
        Divider()
        if let note = model.comparisonNote(model.selected) {
          Text(note).font(.callout).foregroundStyle(Palette.amber).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
        }
        if let report = model.detailsReport(model.selected) {
          VStack(alignment: .leading) {
            HStack {
              Text("Load").fontWeight(.medium)
              Text(
                report.probes.load.value.map { String(format: "%.2f / %d cpus", $0.one, $0.cpus) }
                  ?? "Unavailable"
              ).monospacedDigit().foregroundStyle(Palette.muted)
              Spacer()
              Picker("History", selection: $hours) {
                Text("1h").tag(1)
                Text("24h").tag(24)
              }.pickerStyle(.segmented).labelsHidden().frame(width: 120)
            }
            LoadChart(samples: report.loadHistory, now: report.agent.now, hours: hours)
          }
          Grid(horizontalSpacing: 32, verticalSpacing: 20) {
            GridRow {
              UsageMeter(name: "Memory", usage: report.probes.memory.value)
              UsageMeter(name: "Disk", usage: report.probes.disk.value)
            }
            GridRow {
              VStack(alignment: .leading) {
                Text(
                  report.probes.battery.value.map {
                    "Battery · \(Int($0.percent))%" + ($0.charging ? " · charging" : "")
                  } ?? "Battery · none")
                Dots(
                  fraction: (report.probes.battery.value?.percent ?? 0) / 100,
                  color: report.probes.battery.value?.charging == true ? Palette.green : Palette.ink
                )
              }
              VStack(alignment: .leading) {
                Text(
                  report.probes.temperature.value.map { "Temperature · \(Int($0.celsius))°C" }
                    ?? "Temperature · unavailable")
                Dots(
                  fraction: (report.probes.temperature.value?.celsius ?? 0) / 100,
                  color: (report.probes.temperature.value?.celsius ?? 0) >= 80
                    ? Palette.amber : Palette.ink)
              }
            }
          }.font(.callout)
        } else {
          ContentUnavailableView(
            "No agent report", systemImage: "network",
            description: Text(
              model.observations[model.selected]?.error ?? "This machine does not run an agent."))
        }
        if !machine.services.isEmpty {
          Divider()
          Text("Services").fontWeight(.medium)
          ForEach(Array(machine.services.enumerated()), id: \.offset) { index, service in
            if let url = URL(string: service.url) {
              HStack {
                Link(destination: url) {
                  HStack {
                    ServiceIcon(service: service)
                    Text(service.name)
                    Image(systemName: "arrow.up.right")
                  }
                }
                Spacer()
                Text(model.health["\(model.selected)/\(index)"] ?? "No health check").font(.caption)
                  .foregroundStyle(Palette.muted)
              }
            }
          }
        }
        Spacer(minLength: 0)
        if let checkout = model.checkout {
          Button(
            checkout.dirty
              ? "Checkout: uncommitted changes"
              : "Checkout: \(checkout.counts.ahead) unpushed · \(checkout.counts.behind) unpulled",
            action: model.loadChanges
          ).buttonStyle(.plain).foregroundStyle(Palette.accent)
        }
      } else {
        ContentUnavailableView(
          "Add your machines", systemImage: "desktopcomputer",
          description: Text("Edit the fleet file to get started."))
        Button("Edit fleet", action: model.editFleet)
      }
    }
  }
  private func openTerminal() {
    if model.startTerminal(model.selected) != nil {
      openWindow(id: TerminalWindow.id, value: model.selected)
    }
  }
}
