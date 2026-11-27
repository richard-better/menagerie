import MenagerieCore
import SwiftUI

struct FleetView: View {
  @Bindable var model: Model
  var body: some View {
    VStack(spacing: 0) {
      MachineStrip(model: model)
      ScrollView {
        MachineDetails(model: model).frame(maxWidth: .infinity, alignment: .leading)
          .padding(26).padding(.top, 10)
      }
      .defaultScrollAnchor(.top).id(model.selected)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(
        NotchedPanel(fraction: selectedFraction).fill(Palette.panel)
          .animation(.snappy, value: selectedFraction))
      HStack {
        Text(model.error ?? model.summary).lineLimit(1)
        Spacer()
        if let updated = model.updated {
          Text("Updated \(updated.formatted(.dateTime.hour().minute().second()))")
        }
      }.font(.caption).foregroundStyle(Palette.muted).padding(12)
    }.foregroundStyle(Palette.ink).background(Palette.background).tint(Palette.tint)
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
          Button("Refresh", systemImage: "arrow.clockwise", action: model.refresh)
        }
        ToolbarItem {
          Button("Edit Fleet File", systemImage: "doc.text", action: model.editFleet)
            .help("Edit the fleet file")
        }
        ToolbarItem {
          Button("Inspector", systemImage: "sidebar.trailing") {
            model.isInspectorPresented.toggle()
          }.help("Show or hide the log and missing changes")
        }
      }
      .inspector(isPresented: $model.isInspectorPresented) { InspectorView(model: model) }
      .sheet(isPresented: $model.isCommitSheetPresented) { CommitSheet(model: model) }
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
}
