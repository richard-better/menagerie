import MenagerieCore
import SwiftUI

/// The fleet window: the machines in a column down the left, the selected
/// machine in the panel beside it, pointed at by its notch.
struct FleetView: View {
  @Bindable var model: Model
  @State private var columnScrolled: CGFloat = 0
  /// The header's height, level with the traffic lights.
  static let headerHeight: CGFloat = 52
  @State private var width: CGFloat = 0
  /// Wide enough for the column, the details and the history side by side;
  /// narrower, the history takes the details' place.
  static let sideBySideWidth: CGFloat = 1100
  var body: some View {
    // The notch reaches into the column, so a machine's highlight has the same
    // space on both sides.
    HStack(spacing: -NotchedPanel.depth) {
      MachineColumn(model: model, scrolled: $columnScrolled)
        .padding(.top, Self.headerHeight)
      VStack(alignment: .leading, spacing: 0) {
        header
        if historyInPlace {
          HistoryPanel(model: model).padding(.leading, NotchedPanel.depth)
            .transition(.opacity)
        } else {
          ScrollView {
            MachineDetails(model: model)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(Metrics.panelPadding).padding(.leading, NotchedPanel.depth)
          }
          .defaultScrollAnchor(.top).id(model.selected)
          .transition(.opacity)
          .animation(.easeOut(duration: 0.15), value: model.selected)
        }
      }
      .animation(.easeOut(duration: 0.15), value: historyInPlace)
      // Scrolled content stays inside the panel instead of drawing under the column.
      .clipShape(panelShape)
      .background(panelShape.fill(Palette.panel).animation(.snappy, value: model.selected))
    }
    .foregroundStyle(Palette.ink)
    .background(Palette.background)
    // The column and the panel run from the top of the window, so the title
    // bar belongs to each rather than spanning both.
    .ignoresSafeArea(.container, edges: .top)
    .inspector(isPresented: historyBeside) {
      HistoryPanel(model: model)
    }
    .onGeometryChange(for: CGFloat.self) {
      $0.size.width
    } action: {
      width = $0
    }
    .navigationTitle(model.selected.isEmpty ? "Menagerie" : model.selected)
    .frame(minWidth: 680, minHeight: 520)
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
  private var isWide: Bool { width >= Self.sideBySideWidth }
  /// The history beside the details, in the inspector.
  private var historyBeside: Binding<Bool> {
    Binding {
      model.isHistoryPresented && isWide
    } set: {
      if isWide { model.isHistoryPresented = $0 }
    }
  }
  /// The history in the details' place, in a window too narrow for both.
  private var historyInPlace: Bool { model.isHistoryPresented && !isWide }
  /// The selected machine's name and state, level with the window's controls,
  /// or the way back to them while the history takes their place.
  private var header: some View {
    HStack(spacing: 12) {
      if historyInPlace {
        Button("Back", systemImage: "chevron.left") { model.isHistoryPresented = false }
          .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle)
          .controlSize(.large)
          .help("Back to \(model.selected)")
      }
      VStack(alignment: .leading, spacing: 1) {
        Text(historyInPlace ? "History" : model.selected.isEmpty ? "Menagerie" : model.selected)
          .font(.headline)
        let detail = historyInPlace ? model.selected : subtitle
        if !detail.isEmpty {
          Text(detail).font(.subheadline).foregroundStyle(Palette.muted)
        }
      }
      .lineLimit(1)
      Spacer(minLength: 0)
      historyButton
    }
    .padding(.leading, Metrics.panelPadding + NotchedPanel.depth)
    .padding(.trailing, Metrics.panelPadding)
    .frame(maxWidth: .infinity, minHeight: Self.headerHeight, alignment: .leading)
  }
  /// Filled sage while the history shows, as a toggle in a toolbar would be.
  @ViewBuilder private var historyButton: some View {
    let button = Button(
      "History", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90"
    ) {
      model.isHistoryPresented.toggle()
    }
    Group {
      if model.isHistoryPresented {
        button.buttonStyle(.glassProminent).tint(Palette.tint)
      } else {
        button.buttonStyle(.glass)
      }
    }
    .labelStyle(.iconOnly).buttonBorderShape(.circle).controlSize(.large)
    .help("Show the checkout's history and where each machine is")
    .accessibilityAddTraits(model.isHistoryPresented ? .isSelected : [])
  }
  private var panelShape: NotchedPanel {
    NotchedPanel(notch: notch, pointing: !model.selected.isEmpty)
  }
  private var subtitle: String {
    guard let machine = model.fleet?.machines[model.selected] else { return "" }
    return machineToolbarSubtitle(machine, report: model.detailsReport(model.selected))
  }
  private var notch: CGFloat {
    Self.headerHeight
      + MachineColumn.notch(at: model.fleet?.order.firstIndex(of: model.selected) ?? 0)
      - columnScrolled
  }
}
