import MenagerieCore
import SwiftUI

struct FlakeRow: View {
  let input: FlakeLock.Input
  @Bindable var state: FlakeState
  let selected: Bool
  let inspect: () -> Void

  var body: some View {
    HStack(spacing: 10) {
      ZStack {
        if state.selectable(input) {
          Toggle("Include \(input.id)", isOn: $state.selection[contains: input.id])
            .labelsHidden().toggleStyle(.checkbox).disabled(state.checking)
        }
      }.frame(width: 18)
      Button(action: inspect) {
        HStack(spacing: 10) {
          avatar
          VStack(alignment: .leading, spacing: 3) {
            Text(input.id).fontWeight(selected || state.available(input) ? .semibold : .regular)
              .foregroundStyle(selected || state.selectable(input) ? Palette.ink : Palette.muted)
            if state.available(input), let check = state.checks[input.id] {
              Text(check.summary).font(.callout).foregroundStyle(Palette.muted)
            } else if state.failures[input.id] != nil {
              Text("Check failed").font(.callout).foregroundStyle(Palette.amber)
            } else if input.canUpdate && (input.repository == nil || input.revision == nil) {
              Text("Via Nix").font(.callout).foregroundStyle(Palette.muted)
            }
          }.lineLimit(1).truncationMode(.middle)
        }
        .padding(.trailing, 20).frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
        .contentShape(.rect)
      }.buttonStyle(.plain).help(input.source)
    }.padding(.leading, 20).modifier(SidebarSelection(selected: selected))
  }

  private var avatar: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 7).fill(Palette.raised)
      if let image = input.owner.flatMap({ state.avatars[$0] }) {
        Image(nsImage: image).resizable().scaledToFit().background(Palette.panel)
      } else {
        Text(String((input.owner ?? input.id).prefix(2)).uppercased()).font(.callout.bold())
      }
    }.frame(width: 30, height: 30).clipShape(.rect(cornerRadius: 7)).accessibilityHidden(true)
  }
}
