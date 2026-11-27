import MenagerieCore
import SwiftUI

/// The status item's popover: every machine with its state and services, a Sync
/// action where one is needed, and a footer to open the window or Settings.
struct FleetPopover: View {
  @Bindable var model: Model
  var open: () -> Void
  var openSettings: () -> Void
  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 2) {
        ForEach(model.fleet?.order ?? [], id: \.self) { name in
          if let machine = model.fleet?.machines[name] {
            if name != model.fleet?.order.first { Divider().padding(.horizontal, 8) }
            PopoverMachineRow(model: model, name: name, machine: machine, open: open)
          }
        }
        if model.fleet?.order.isEmpty ?? true {
          ContentUnavailableView(
            "No Machines", systemImage: "desktopcomputer",
            description: Text("Add machines to the fleet file to see them here."))
        }
      }
      .padding(6)
      if let error = model.error {
        Label(error, systemImage: "exclamationmark.triangle").font(.callout)
          .foregroundStyle(Palette.amber).textSelection(.enabled).lineLimit(4)
          .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
          .padding(.bottom, 10)
      }
      Divider()
      HStack(spacing: 8) {
        Text(model.summary).font(.callout).foregroundStyle(Palette.muted)
        Spacer()
        Button("Open Menagerie", systemImage: "macwindow", action: open)
          .help("Open the fleet window")
        Button("Settings", systemImage: "gearshape", action: openSettings)
          .help("Settings")
      }
      .labelStyle(.iconOnly).buttonStyle(.borderless).controlSize(.large)
      .padding(.horizontal, 16).padding(.vertical, 10)
    }
    .frame(width: 420)
    .foregroundStyle(Palette.ink)
    .tint(Palette.tint)
  }
}
