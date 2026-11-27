import MenagerieCore
import SwiftUI

struct FleetView: View {
  @Bindable var model: Model
  @State private var hours = 24
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        ForEach(model.fleet?.order ?? [], id: \.self) { name in
          if let machine = model.fleet?.machines[name] {
            Button {
              model.selected = name
              model.page = "details"
            } label: {
              VStack(spacing: 7) {
                DeviceIcon(
                  machine: machine, status: model.status(name), size: 28, badge: 9,
                  tint: model.selected == name ? Palette.ink : Palette.muted)
                HStack(spacing: 4) {
                  Text(name).lineLimit(1)
                  // Only drift is worth words here: the strip has no Sync action.
                  if model.status(name).needsSync {
                    Text(model.status(name).label).foregroundStyle(Palette.amber)
                  }
                }.font(.caption)
              }.frame(maxWidth: .infinity).padding(.vertical, 10).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(model.selected == name ? .isSelected : [])
          }
        }
      }
      VStack(alignment: .leading, spacing: 20) {
        if model.page != "details" {
          HStack {
            Button("Back", systemImage: "chevron.left") { model.page = "details" }
            Text(model.page.capitalized).foregroundStyle(Palette.muted)
            Spacer()
            if model.page == "terminal", let session = model.terminals[model.selected] {
              Button("End session") {
                session.transport.stop()
                model.terminals[model.selected] = nil
                model.page = "details"
              }
            }
          }.buttonStyle(PanelButtonStyle())
        }
        switch model.page {
        case "commit": CommitPage(model: model)
        case "changes":
          ScrollView {
            Text(
              model.missingChanges(model.selected) ?? "No known missing commits"
            ).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
          }
        case "log": log
        case "terminal":
          if let session = model.terminals[model.selected] {
            TerminalPage(session: session).id(ObjectIdentifier(session)).frame(
              maxWidth: .infinity, maxHeight: .infinity)
          }
        default:
          ScrollView {
            VStack(alignment: .leading, spacing: 20) { details }
              .frame(maxWidth: .infinity, alignment: .leading)
          }.defaultScrollAnchor(.top).id(model.selected)
        }
      }.padding(26).padding(.top, 10).frame(
        maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading
      )
      .background(NotchedPanel(fraction: selectedFraction).fill(Palette.panel))
      HStack {
        Text(model.error ?? model.summary).lineLimit(1)
        Spacer()
        if let updated = model.updated {
          Text("Updated \(updated.formatted(.dateTime.hour().minute().second()))")
        }
      }.font(.caption).foregroundStyle(Palette.muted).padding(12)
    }.foregroundStyle(Palette.ink).background(Palette.background).preferredColorScheme(.dark)
      .frame(minWidth: 680, minHeight: 520)
      // One surface from the traffic lights down to the panel, as in the
      // reference: no title, no separate title bar colour.
      .toolbar(removing: .title)
      .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
      .toolbar {
        // Pinned right: without a title the default placement drifts left,
        // next to the traffic lights.
        ToolbarSpacer(.flexible)
        ToolbarItem {
          Button("Refresh", systemImage: "arrow.clockwise") {
            Task {
              await model.reload()
              await model.poll()
            }
          }
        }
        ToolbarItem { Button("Edit fleet", systemImage: "gearshape", action: model.editFleet) }
      }
      .confirmationDialog(
        "Roll back \(model.rollbackRequest ?? "")?", isPresented: $model.isConfirmingRollback,
        titleVisibility: .visible
      ) {
        Button("Roll Back", role: .destructive, action: model.confirmRollback)
      } message: {
        Text(
          "This switches the machine to its previous generation. Sync again to return to your checkout."
        )
      }
  }
  var selectedFraction: CGFloat {
    let order = model.fleet?.order ?? []
    return (CGFloat(order.firstIndex(of: model.selected) ?? 0) + 0.5) / CGFloat(max(1, order.count))
  }
  @ViewBuilder var details: some View {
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
            Text((revision.generation.map { "generation \($0) · " } ?? "") + revision.rev.prefix(7))
              .font(.caption.monospaced()).foregroundStyle(Palette.muted).textSelection(.enabled)
          }
        }
      }.fixedSize(horizontal: false, vertical: true)
      GlassEffectContainer {
        HStack {
          Button("Changes") { model.page = "changes" }
          Button("Terminal", action: model.openTerminal).disabled(!model.canOpenTerminal)
          Button("Log") { model.page = "log" }
          Spacer()
          Button("Sync", systemImage: "arrow.trianglehead.2.clockwise") {
            model.deploy(model.selected, action: .sync)
          }.buttonStyle(PanelButtonStyle(primary: true)).disabled(
            machine.sync == nil || model.jobs[model.selected]?.running == true)
          Menu("More", systemImage: "ellipsis") {
            Button("Roll Back…", systemImage: "arrow.uturn.backward") {
              model.requestRollback(model.selected)
            }
          }.labelStyle(.iconOnly).menuIndicator(.hidden).disabled(machine.sync == nil)
        }.buttonStyle(PanelButtonStyle())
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
                color: report.probes.battery.value?.charging == true ? Palette.green : Palette.ink)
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
  @ViewBuilder var log: some View {
    if let job = model.jobs[model.selected] {
      HStack {
        Text(job.result ?? "Running…")
        Spacer()
        if job.running { Button("Cancel") { job.cancel.cancel() } }
      }
      ScrollView {
        Text(job.text).font(.system(.caption, design: .monospaced)).textSelection(.enabled).frame(
          maxWidth: .infinity, alignment: .leading)
      }.frame(maxHeight: .infinity)
    } else {
      Text("No sync has run for this machine.")
      Spacer()
    }
  }
}
