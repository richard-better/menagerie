import MenagerieCore
import SwiftUI

/// The fleet as a column of device icons down the left of the window; the
/// selected machine is bright and the panel beside it points at it.
struct MachineColumn: View {
  @Bindable var model: Model
  /// How far the machines have scrolled, so the notch can follow them.
  @State private var scrolled: CGFloat = 0
  static let width: CGFloat = 146
  static let itemHeight: CGFloat = 88
  static let spacing: CGFloat = 4
  static let inset: CGFloat = 8
  /// Where the panel's notch points: the middle of the selected machine's item.
  private var notch: CGFloat? {
    guard let index = model.fleet?.order.firstIndex(of: model.selected) else { return nil }
    return Self.inset + CGFloat(index) * (Self.itemHeight + Self.spacing) + Self.itemHeight / 2
      - scrolled
  }
  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        VStack(spacing: Self.spacing) {
          ForEach(model.fleet?.order ?? [], id: \.self) { name in
            if let machine = model.fleet?.machines[name] {
              item(name, machine)
            }
          }
        }
        .padding(.vertical, Self.inset).padding(.horizontal, 12)
      }
      .overlay {
        if let notch {
          Notch(y: notch).fill(Palette.panel)
            .animation(.snappy, value: model.selected)
            .allowsHitTesting(false)
        }
      }
      // Machines scrolled up stay out from under the window's controls.
      .clipped()
      // A machine chosen from the keyboard or the menu scrolls into view.
      .onChange(of: model.selected) { _, name in
        withAnimation(.snappy) { proxy.scrollTo(name) }
      }
    }
    .scrollBounceBehavior(.basedOnSize)
    .onScrollGeometryChange(for: CGFloat.self) {
      $0.contentOffset.y + $0.contentInsets.top
    } action: {
      scrolled = $1
    }
    // The fleet's actions sit at the foot of the fleet, apart from the machine's.
    .safeAreaInset(edge: .bottom, spacing: 0) {
      HStack(spacing: 0) {
        Button("Refresh", systemImage: "arrow.clockwise", action: model.refresh)
          .help(
            model.updated.map {
              "Checked \($0.formatted(.relative(presentation: .named))). Check again now."
            } ?? "Check every machine now")
        if model.fleet?.repoPath != nil {
          Button("Flake Updates", systemImage: "shippingbox") { model.focus = .inputs }
            .help("Check for flake input updates")
        }
        Button("Edit Fleet File", systemImage: "list.bullet.rectangle", action: model.editFleet)
          .help("Edit the fleet file")
      }
      // One glass capsule holding the fleet actions, like a toolbar group.
      .labelStyle(.iconOnly).buttonStyle(FooterButtonStyle())
      .glassEffect(.regular.interactive(), in: .capsule)
      .padding(14)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .frame(width: Self.width)
    // The column's own colour, not the sidebar material, so the notch reads.
    .background(Palette.background.ignoresSafeArea())
  }
  private func item(_ name: String, _ machine: Machine) -> some View {
    let selected = model.selected == name
    let status = model.status(name)
    return Button {
      model.selected = name
    } label: {
      VStack(spacing: 4) {
        DeviceIcon(
          machine: machine, status: status, size: 28, badge: 9,
          tint: AnyShapeStyle(selected ? Palette.ink : Palette.muted))
        Text(name).lineLimit(2).multilineTextAlignment(.center)
          .font(.callout)
          .foregroundStyle(selected ? Palette.ink : Palette.muted)
        if model.jobs[name]?.running == true {
          ProgressView().controlSize(.mini)
        } else if status.needsSync {
          Text(status.label).font(.callout).monospacedDigit().foregroundStyle(Palette.amber)
        }
      }
      .padding(6)
      .frame(maxWidth: .infinity).frame(height: Self.itemHeight).contentShape(.rect)
      .hoverHighlight()
    }
    .buttonStyle(.plain)
    .help([machine.role, driftDescription(status)].compactMap(\.self).joined(separator: "\n"))
    .accessibilityLabel(machineAccessibilityLabel(name, status: status))
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

/// A borderless icon button sized for the column's glass capsule.
private struct FooterButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 15, weight: .medium))
      .frame(width: 38, height: 36).contentShape(.rect)
      .opacity(configuration.isPressed ? 0.5 : 1)
  }
}
