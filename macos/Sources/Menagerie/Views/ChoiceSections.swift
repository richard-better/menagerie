import MenagerieCore
import SwiftUI

/// The choices on a machine's page: a heading and its pickers each.
struct ChoiceSections: View {
  var model: Model
  var body: some View {
    ForEach(model.offers(on: model.selected), id: \.plugin.id) { choice in
      Divider()
      VStack(alignment: .leading, spacing: 10) {
        Text(choice.plugin.definition.title).font(Metrics.heading)
        ChoiceRows(model: model, plugin: choice.plugin, subjects: choice.subjects)
          .labeledContentStyle(ChoiceRowStyle()).padding(.horizontal, 8)
      }
    }
  }
}
