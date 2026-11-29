import MenagerieCore
import SwiftUI

/// Commits chosen files from your configuration checkout and pushes them.
struct CommitSheet: View {
  @Bindable var model: Model
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 2) {
        Text("Commit Checkout Changes").font(.title2).bold()
        if let context = model.commitContext {
          Text("\(context.repo) on \(context.branch)").font(.callout)
            .foregroundStyle(Palette.muted).truncationMode(.middle).lineLimit(1)
        }
      }
      Group {
        if model.loadingChanges {
          ProgressView("Loading changes…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.files.isEmpty {
          ContentUnavailableView(
            "Nothing to Commit", systemImage: "checkmark.circle",
            description: Text("Your checkout has no uncommitted changes."))
        } else {
          List(model.files) { change in
            CommitFileRow(change: change, included: $model.included[contains: change.path])
          }
          .listStyle(.bordered(alternatesRowBackgrounds: true))
        }
      }
      // Takes the sheet's spare height, so the title stays at the top.
      .frame(minHeight: 180, maxHeight: .infinity)
      .disabled(model.committing)
      TextField("Commit message", text: $model.message, axis: .vertical)
        .lineLimit(1...3).textFieldStyle(.roundedBorder).disabled(model.committing)
        .onChange(of: model.message) { _, message in
          let line = Commit.oneLine(message)
          if line != message { model.message = line }
        }
      if !model.commitNote.isEmpty {
        Text(model.commitNote).font(.callout).foregroundStyle(Palette.muted)
          .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
      }
      HStack {
        Button(action: model.draft) {
          if model.drafting {
            HStack(spacing: 6) {
              ProgressView().controlSize(.small)
              Text("Drafting…")
            }
          } else {
            Label("Draft Message", systemImage: "sparkles")
          }
        }
        .disabled(
          model.drafting || model.committing || model.loadingChanges
            || model.commitContext?.draftCommand == nil)
        Spacer()
        // A commit under way runs to its end; closing would only hide how it went.
        Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
          .disabled(model.committing)
        Button(model.committing ? "Committing…" : "Commit and Push") { model.commit() }
          .buttonStyle(.glassProminent).tint(Palette.tint).keyboardShortcut(.defaultAction)
          .disabled(
            model.committing || model.drafting || model.included.isEmpty
              || model.message.allSatisfy(\.isWhitespace))
      }
      .buttonStyle(.glass).controlSize(.large)
    }
    .padding(20)
    .frame(minWidth: 560, idealWidth: 620, minHeight: 440, idealHeight: 520)
  }
}
