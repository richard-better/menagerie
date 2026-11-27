import MenagerieCore
import SwiftUI

struct CommitSheet: View {
  @Bindable var model: Model
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Commit checkout changes").font(.title2)
      List(model.files) { change in
        Toggle(
          isOn: Binding(
            get: { model.included.contains(change.path) },
            set: {
              if $0 {
                model.included.insert(change.path)
              } else {
                model.included.remove(change.path)
              }
            })
        ) {
          HStack {
            Text(change.path).textSelection(.enabled)
            Spacer()
            Text(change.kind).foregroundStyle(Palette.muted)
            if let lines = change.lines {
              Text("+\(lines.added) -\(lines.removed)").font(.caption.monospacedDigit())
                .foregroundStyle(Palette.muted)
            }
          }
        }.toggleStyle(.checkbox)
      }.scrollContentBackground(.hidden).disabled(model.committing)
      TextField(
        "Commit message",
        text: Binding(get: { model.message }, set: { model.message = Commit.oneLine($0) })
      ).textFieldStyle(
        .roundedBorder
      ).disabled(model.committing)
      Text(model.commitNote).font(.caption).textSelection(.enabled)
      HStack {
        Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
        Button(model.drafting ? "Drafting…" : "Draft message", action: model.draft).disabled(
          model.drafting || model.committing || model.loadingChanges
            || model.commitContext?.draftCommand == nil)
        Spacer()
        Button(model.committing ? "Committing…" : "Commit and push", action: model.commit)
          .buttonStyle(.glassProminent).keyboardShortcut(.defaultAction).disabled(
            model.committing || model.drafting || model.included.isEmpty || model.message.isEmpty)
      }.buttonStyle(.glass)
    }
    .padding(20)
    .tint(Palette.tint)
    .frame(minWidth: 560, idealWidth: 620, minHeight: 440, idealHeight: 520)
  }
}
