import MenagerieCore
import SwiftUI

struct FleetView: View {
  @Bindable var model: Model
  var body: some View {
    VStack(spacing: 0) {
      MachineStrip(model: model)
      ScrollView {
        MachineDetails(model: model)
          .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
          .padding(Metrics.panelPadding).padding(.top, 10)
          .frame(maxWidth: .infinity)
      }
      .defaultScrollAnchor(.top).id(model.selected)
      // Scrolled content stays inside the panel instead of drawing under the strip.
      .clipped()
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(
        NotchedPanel(fraction: selectedFraction).fill(Palette.panel)
          .animation(.snappy, value: selectedFraction))
      HStack {
        Text(model.error ?? model.summary).lineLimit(1)
        Spacer()
        if let updated = model.updated {
          // Polls land every ten seconds; a clock ticking by the second is noise.
          TimelineView(.periodic(from: .now, by: 30)) { _ in
            Text("Updated \(updated, format: .relative(presentation: .named))")
          }
          .help(updated.formatted(date: .omitted, time: .standard))
        }
      }.font(.callout).foregroundStyle(Palette.muted)
        .padding(.horizontal, Metrics.rowPadding).padding(.vertical, 8)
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
      .inspector(isPresented: $model.isInspectorPresented) {
        InspectorView(model: model).tint(Palette.tint)
      }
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
