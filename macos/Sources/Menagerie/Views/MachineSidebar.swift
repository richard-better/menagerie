import MenagerieCore
import SwiftUI

/// The fleet as a source list, one row per machine.
struct MachineSidebar: View {
  @Bindable var model: Model
  var body: some View {
    List(selection: $model.sidebarSelection) {
      ForEach(model.fleet?.order ?? [], id: \.self) { name in
        if let machine = model.fleet?.machines[name] {
          MachineSidebarRow(
            name: name, machine: machine, status: model.status(name), job: model.jobs[name],
            selected: model.selected == name
          )
          .tag(name)
        }
      }
    }
    .listStyle(.sidebar)
    // The fleet's actions sit at the foot of the fleet, apart from the machine's.
    .safeAreaInset(edge: .bottom, spacing: 0) {
      GlassEffectContainer {
        HStack(spacing: 8) {
          Button("Refresh", systemImage: "arrow.clockwise", action: model.refresh)
            .help(
              model.updated.map {
                "Checked \($0.formatted(.relative(presentation: .named))). Check again now."
              } ?? "Check every machine now")
          Button("Edit Fleet File", systemImage: "list.bullet.rectangle", action: model.editFleet)
            .help("Edit the fleet file")
          Spacer()
        }
      }
      .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large)
      .padding(14)
    }
  }
}
