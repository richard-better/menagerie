import FleetKit
import SwiftUI

/// Something to choose for the machine on the page.
struct ChoiceSection: View {
  @Environment(FleetStore.self) private var store
  var offer: FleetStore.Offer
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(offer.plugin.definition.title).font(.title3.weight(.semibold))
        Spacer(minLength: 8)
        ChoicePicker(offer: offer)
      }
      if let problem = store.choices[offer.plugin].problem { ChoiceProblem(text: problem) }
    }
    .card()
  }
}
