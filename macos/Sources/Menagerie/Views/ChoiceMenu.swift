import MenagerieCore
import SwiftUI

/// What is chosen for a machine, a pop-up button with the other options.
struct ChoiceMenu: View {
  var title: String
  var subject: ChoiceList.Subject
  var options: [ChoiceList.Option]
  var changing: Bool
  var disabled: Bool
  var choose: (String) -> Void
  var body: some View {
    Menu {
      Picker(
        title,
        selection: Binding(
          get: { subject.option },
          set: { if let option = $0, option != subject.option { choose(option) } })
      ) {
        ForEach(options) { Text($0.label).tag(Optional($0.id)) }
      }
      .pickerStyle(.inline).labelsHidden()
    } label: {
      // The control keeps its size while the change is on its way.
      ZStack {
        HStack(spacing: 6) {
          Text(chosen)
          Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
            .foregroundStyle(Palette.muted).accessibilityHidden(true)
        }
        .opacity(changing ? 0 : 1)
        if changing { ProgressView().controlSize(.small) }
      }
      .foregroundStyle(Palette.ink).padding(.horizontal, 14).padding(.vertical, 6)
      .contentShape(.capsule)
      // A menu's own glass button is a flat grey, unlike the buttons above.
      .glassEffect(.regular.interactive(), in: .capsule)
      .overlay { Capsule().strokeBorder(Palette.ink.opacity(0.12)).allowsHitTesting(false) }
    }
    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
    .fixedSize()
    .disabled(disabled)
    .accessibilityLabel(title).accessibilityValue(chosen)
  }
  private var chosen: String {
    options.first { $0.id == subject.option }?.label ?? "Not set"
  }
}
