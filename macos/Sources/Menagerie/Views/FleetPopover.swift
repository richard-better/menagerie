import MenagerieCore
import SwiftUI

/// The status item's popover: every machine with its services and a Sync action
/// where one is needed. It marks only what is wrong: an offline machine, a
/// service that is down. Open, Settings and the fleet file are in the right-click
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
