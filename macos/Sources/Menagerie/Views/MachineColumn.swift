import MenagerieCore
import SwiftUI

struct MachineColumn: View {
  let model: Model
  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        VStack(spacing: 4) {
          if model.singleMachine, let machine = model.fleet?.machines[model.selected] {
            identity(machine)
          } else {
            ForEach(model.fleet?.order ?? [], id: \.self) { name in
              if let machine = model.fleet?.machines[name] { item(name, machine) }
            }
          }
        }.padding(.vertical, 8)
      }
      .onChange(of: model.selected) { _, name in
        withAnimation(.snappy) { proxy.scrollTo(name) }
      }
    }
    .scrollBounceBehavior(.basedOnSize)
    .frame(maxWidth: .infinity)
    .safeAreaInset(edge: .bottom) {
      FleetActions(model: model).padding(.bottom, 14)
    }
    #if MENAGERIE_MESH
      .safeAreaInset(edge: .bottom) {
        Button("Mesh", systemImage: "point.3.connected.trianglepath.dotted") {
          model.focus = .mesh
        }
        .buttonStyle(.glass).controlSize(.large).padding(.bottom, 14)
        .help("Preview internet routes across the fleet")
      }
    #endif
    .background(Palette.background.ignoresSafeArea())
    .contextMenu {
      Button("Refresh", systemImage: "arrow.clockwise", action: model.refresh)
      Button("Edit Fleet File…", systemImage: "list.bullet.rectangle", action: model.editFleet)
      if Tailnet.executable != nil {
        Button("Add Machines…", systemImage: "plus") { model.focus = .tailnet }
      }
      Button("Pair iPhone…", systemImage: "iphone") { model.isPairing = true }
        .disabled(!model.canPair)
    }
  }

  @ViewBuilder private func identity(_ machine: Machine) -> some View {
    let report = model.detailsReport(model.selected)
    let status = model.status(model.selected)
    VStack(alignment: .leading, spacing: 6) {
      DeviceIcon(machine: machine, status: status, size: 44, badge: 12).padding(.bottom, 6)
      Text(model.selected).font(.title.bold()).lineLimit(2).truncationMode(.middle)
      // With nothing to sync from, that it does not sync is no news.
      Text(
        model.fleet?.repoPath == nil && machine.sync == nil
          ? machineToolbarSubtitle(machine, report: report)
          : machineSubtitle(machine, uptime: report?.probes.system.value?.uptimeS)
      )
      .foregroundStyle(Palette.muted).font(.callout)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 24).padding(.vertical, 18)
    .modifier(SidebarSelection(selected: true))
    .accessibilityElement(children: .combine)
    .accessibilityLabel(machineAccessibilityLabel(model.selected, status: status))
    .help(machine.role ?? model.selected)
    if let report {
      ResourceGrid(report: report, columns: 1, showDisk: model.showDisk)
        .font(.callout).padding(.horizontal, 20).padding(.vertical, 20)
    }
  }

  private func item(_ name: String, _ machine: Machine) -> some View {
    let selected = model.selected == name
    let status = model.status(name)
    return Button {
      model.selected = name
    } label: {
      VStack(spacing: 6) {
        DeviceIcon(
          machine: machine, status: status, size: 28, badge: 9,
          tint: AnyShapeStyle(selected ? Palette.ink : Palette.muted))
        // Reserve the selected name's wrapping and one status line in every state.
        ZStack {
          Text(name).fontWeight(.semibold).hidden()
          Text(name).fontWeight(selected ? .semibold : .regular)
        }
        .font(.callout).lineLimit(2).multilineTextAlignment(.center)
        .foregroundStyle(selected ? Palette.ink : Palette.muted)
        ZStack {
          Text(" ").hidden()
          if model.jobs[name]?.running == true {
            ProgressView().controlSize(.mini)
          } else if status.needsSync && (!selected || machine.sync == nil) {
            Text(status.label).monospacedDigit().foregroundStyle(Palette.amber)
          }
        }.font(.callout)
      }
      .padding(.horizontal, 12)
      .frame(maxWidth: .infinity).frame(minHeight: 94).contentShape(.rect)

    }
    .buttonStyle(.plain)
    .modifier(SidebarSelection(selected: selected))
    .help([machine.role, driftDescription(status)].compactMap(\.self).joined(separator: "\n"))
    .accessibilityLabel(machineAccessibilityLabel(name, status: status))
  }
}
