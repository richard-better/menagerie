import FleetKit
import SwiftUI

/// Something to choose for this iPhone, among the machines, which it is not one
/// of. Its card is laid out as theirs.
struct OwnChoiceCard: View {
  @Environment(FleetStore.self) private var store
  var offer: FleetStore.Offer
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 14) {
        Image(systemName: "iphone").font(.system(size: 26)).foregroundStyle(Palette.ink)
          .frame(width: 40).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(offer.plugin.definition.title).font(.headline).foregroundStyle(Palette.ink)
          Text("This iPhone").font(.footnote).foregroundStyle(Palette.muted)
        }
        Spacer(minLength: 8)
        ChoicePicker(offer: offer)
      }
      if let problem = store.choices[offer.plugin].problem {
        ChoiceProblem(text: problem).padding(.leading, 54)
      }
    }
    .card()
  }
}

/// Why a choice could not be read, or did not go through.
struct ChoiceProblem: View {
  var text: String
  var body: some View {
    Text(text).font(.footnote).foregroundStyle(Palette.amber)
      .fixedSize(horizontal: false, vertical: true)
  }
}
