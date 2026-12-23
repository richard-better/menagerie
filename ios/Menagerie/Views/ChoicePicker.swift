import FleetKit
import SwiftUI

/// What is chosen for a device, with the other options in its menu.
struct ChoicePicker: View {
  @Environment(FleetStore.self) private var store
  var offer: FleetStore.Offer
  var body: some View {
    let state = store.choices[offer.plugin]
    Picker(
      offer.plugin.definition.title,
      selection: Binding(
        get: { offer.subject.option },
        set: { option in
          guard let option, option != offer.subject.option else { return }
          Task { await store.choose(option, offer) }
        })
    ) {
      if offer.subject.option == nil { Text("Not Set").tag(String?.none) }
      ForEach(state.list?.options ?? []) { Text($0.label).tag(Optional($0.id)) }
    }
    .pickerStyle(.menu).labelsHidden().tint(Palette.muted).fixedSize()
    .opacity(state.changing == offer.subject.id ? 0 : 1)
    .overlay(alignment: .trailing) {
      if state.changing == offer.subject.id { ProgressView().padding(.trailing, 12) }
    }
    .disabled(state.changing != nil)
    // Its own padding, so that the arrows keep to the card's edge.
    .padding(.trailing, -12)
  }
}
