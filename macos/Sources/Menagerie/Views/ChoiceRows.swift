import MenagerieCore
import SwiftUI

/// A picker for each thing a choice can be made for.
struct ChoiceRows: View {
  var model: Model
  var plugin: ChoicePlugin
  var subjects: [ChoiceList.Subject]
  var body: some View {
    let state = model.choices[plugin.id] ?? ChoiceState()
    ForEach(subjects) { subject in
      LabeledContent {
        if state.changing == subject.id { ProgressView().controlSize(.small) }
        Picker(
          subject.label,
          selection: Binding(
            get: { subject.option },
            set: { option in
              guard let option, option != subject.option else { return }
              Task { await model.choose(option, for: subject.id, plugin) }
            })
        ) {
          if subject.option == nil { Text("Not set").tag(String?.none) }
          ForEach(state.list?.options ?? []) { Text($0.label).tag(Optional($0.id)) }
        }
        .labelsHidden().fixedSize().disabled(state.changing != nil)
      } label: {
        Text(subject.label)
      }
    }
    if let problem = state.problem {
      Text(problem).foregroundStyle(Palette.amber).textSelection(.enabled)
    } else if state.list == nil {
      Text(state.reading ? "Asking \(plugin.machine)…" : "Not read yet")
        .foregroundStyle(Palette.muted)
    } else if subjects.isEmpty {
      Text("Nothing to choose for").foregroundStyle(Palette.muted)
    }
  }
}
