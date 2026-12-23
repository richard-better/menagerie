import MenagerieCore
import SwiftUI

/// One choice on a machine's page, as a row like a reading: what it is for, and
/// what is chosen, which opens the others.
struct ChoiceMenu: View {
  var subject: ChoiceList.Subject
  var options: [ChoiceList.Option]
  var changing: Bool
  var disabled: Bool
  var choose: (String) -> Void
  var body: some View {
    Menu {
      Picker(
        subject.label,
        selection: Binding(
          get: { subject.option },
          set: { if let option = $0, option != subject.option { choose(option) } })
      ) {
        ForEach(options) { Text($0.label).tag(Optional($0.id)) }
      }
      .pickerStyle(.inline).labelsHidden()
    } label: {
      HStack(spacing: 10) {
        Text(subject.label).foregroundStyle(Palette.ink)
        Spacer(minLength: 8)
        // The mark keeps its place while the change is on its way.
        ZStack(alignment: .trailing) {
          HStack(spacing: 5) {
            Text(chosen)
            Image(systemName: "chevron.up.chevron.down").font(.caption2)
              .accessibilityHidden(true)
          }
          .foregroundStyle(Palette.muted).opacity(changing ? 0 : 1)
          if changing { ProgressView().controlSize(.small) }
        }
      }
      .font(.callout).lineLimit(1).truncationMode(.tail)
      .padding(.horizontal, 8).padding(.vertical, 6).contentShape(.rect)
      .hoverHighlight()
    }
    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
    .disabled(disabled)
    .accessibilityLabel(subject.label).accessibilityValue(chosen)
  }
  private var chosen: String {
    options.first { $0.id == subject.option }?.label ?? "Not set"
  }
}
