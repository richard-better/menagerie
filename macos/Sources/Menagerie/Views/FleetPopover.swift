import MenagerieCore
import SwiftUI

/// The status item's popover: every machine with its services and a Sync action
/// where one is needed. Open, Settings and the fleet file are in the right-click
/// menu, so the popover has no status bar.
struct FleetPopover: View {
  @Bindable var model: Model
  var open: () -> Void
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
    }
    .frame(width: 420)
    // System styles, not the palette's fixed ink, so text stays legible on the
    // popover's glass whatever shows through it.
    .foregroundStyle(.primary)
    .tint(Palette.tint)
  }
}
