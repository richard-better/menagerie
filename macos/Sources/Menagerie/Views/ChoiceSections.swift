import MenagerieCore
import SwiftUI

/// What can be chosen for the machine on the page, a line each. What it is for
/// needs no words: a device's choices are on its own page and nowhere else.
struct ChoiceSections: View {
  var model: Model
  var body: some View {
    ForEach(model.offers(on: model.selected), id: \.plugin.id) { choice in
      let state = model.choices[choice.plugin]
      let title = choice.plugin.definition.title
      Divider()
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text(title).font(Metrics.heading)
            .help(model.plugins.first { $0.id == choice.plugin.id }?.description ?? title)
          Spacer(minLength: 12)
          ChoiceMenu(
            title: title, subject: choice.subject, options: state.list?.options ?? [],
            changing: state.changing == choice.subject.id, disabled: state.changing != nil
          ) { option in
            Task { await model.choose(option, for: choice.subject.id, choice.plugin) }
          }
        }
        if state.problem != nil {
          ChoiceNote(state: state, machine: choice.plugin.machine, isEmpty: false).font(.callout)
        }
      }
    }
  }
}
