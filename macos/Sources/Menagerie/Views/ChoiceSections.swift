import MenagerieCore
import SwiftUI

/// The choices on a machine's page, each under its heading in the columns the
/// services and readings above keep.
struct ChoiceSections: View {
  var model: Model
  var body: some View {
    ForEach(model.offers(on: model.selected), id: \.plugin.id) { choice in
      let state = model.choice(choice.plugin)
      Divider()
      VStack(alignment: .leading, spacing: 4) {
        Text(choice.plugin.definition.title).font(Metrics.heading).padding(.bottom, 4)
        LazyVGrid(
          columns: [
            GridItem(.adaptive(minimum: 250, maximum: 320), spacing: 16, alignment: .leading)
          ],
          alignment: .leading, spacing: 2
        ) {
          ForEach(choice.subjects) { subject in
            ChoiceMenu(
              subject: subject, options: state.list?.options ?? [],
              changing: state.changing == subject.id, disabled: state.changing != nil
            ) { option in
              Task { await model.choose(option, for: subject.id, choice.plugin) }
            }
          }
        }
        ChoiceNote(state: state, machine: choice.plugin.machine, isEmpty: choice.subjects.isEmpty)
          .font(.callout).padding(.horizontal, 8)
      }
    }
  }
}
