import MenagerieCore
import SwiftUI

/// The fleet as a source list, one row per machine, with the fleet's state and
/// last update pinned to the bottom.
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
    .safeAreaInset(edge: .bottom) { FleetFooter(model: model) }
  }
}
