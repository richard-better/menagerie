import MenagerieCore
import SwiftUI

/// The status item's popover: every machine with its services and a Sync action
/// where one is needed. It marks only what is wrong: an offline machine, a
/// service that is down. Open, Settings and the fleet file are in the right-click
/// menu, so the popover has no status bar.
struct FleetPopover: View {
  @Bindable var model: Model
  var open: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var choosingExit = false

  private var local: String? {
    guard let fleet = model.fleet else { return nil }
    return fleet.order.first { name in
      guard let machine = fleet.machines[name] else { return false }
      return Deployment.isLocal(name, machine)
    }
  }

  var body: some View {
    ZStack(alignment: .top) {
      if choosingExit, let name = local, let mesh = model.mesh {
        MeshExitPanel(mesh: mesh, name: name, showsBack: true, close: { choosingExit = false }) {
          model.mesh?.select($0, for: name, releasing: $1)
        }
        .frame(width: 420)
        .transition(reduceMotion ? .opacity : .move(edge: .trailing))
      } else {
        fleetRows.transition(reduceMotion ? .opacity : .move(edge: .leading))
      }
    }
    .clipped()
    .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: choosingExit)
  }

  private var fleetRows: some View {
    VStack(spacing: 0) {
      VStack(spacing: 2) {
        ForEach(model.fleet?.order ?? [], id: \.self) { name in
          if let machine = model.fleet?.machines[name] {
            if name != model.fleet?.order.first { Divider().padding(.horizontal, 8) }
            PopoverMachineRow(model: model, name: name, machine: machine, open: open)
          }
        }
        if let name = local, let mesh = model.mesh {
          Divider().padding(.horizontal, 8)
          Button {
            choosingExit = true
          } label: {
            HStack {
              Label("This Mac · Simulated", systemImage: "network")
              Spacer()
              Text((mesh.routes[name] ?? mesh.direct(name)).title).foregroundStyle(.secondary)
              Image(systemName: "chevron.right").font(.callout)
            }.padding(.horizontal, 12).padding(.vertical, 8).contentShape(.rect)
          }.buttonStyle(.plain).help("Preview this Mac’s internet exit")
        }
        if model.fleet?.order.isEmpty ?? true {
          FleetSetup(model: model)
        }
      }
      .padding(6)
      FleetNotes(model: model).font(.callout).lineLimit(4).padding(.horizontal, 16)
        .padding(.bottom, 10)
    }
    .frame(width: 420)
    // The popover's own corners, measured, which the rows' highlights follow.
    .containerShape(.rect(cornerRadius: 20))
    // System styles, not the palette's fixed ink, so text stays legible on the
    // popover's glass whatever shows through it.
    .foregroundStyle(.primary)
  }
}
