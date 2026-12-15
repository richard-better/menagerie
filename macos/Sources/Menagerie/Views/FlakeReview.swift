import MenagerieCore
import SwiftUI

struct FlakeReview: View {
  let update: FlakeUpdate
  let reload: () -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var message = ""
  @State private var busy = false
  @State private var error: String?
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Review Flake Updates").font(.title2.bold())
      Text(update.changes.joined(separator: ", ")).foregroundStyle(Palette.muted).lineLimit(3)
      ScrollView([.horizontal, .vertical]) {
        Text(patch).font(.system(.callout, design: .monospaced)).textSelection(.enabled).padding(10)
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.panel, in: .rect(cornerRadius: 8))
      if let error {
        ScrollView { Text(error).textSelection(.enabled).foregroundStyle(Palette.amber) }.frame(
          maxHeight: 90)
      } else {
        TextField("Commit message", text: $message).textFieldStyle(.roundedBorder)
        Text(
          "Commit and Push sends \(update.branch) to origin, including any earlier local commits."
        ).font(.callout).foregroundStyle(Palette.muted)
      }
      HStack {
        if busy { ProgressView().controlSize(.small) }
        Spacer()
        Button(error == nil ? "Cancel" : "Close") { dismiss() }.keyboardShortcut(.cancelAction)
        if error == nil {
          Button("Apply Locally") { apply(nil) }
          Button("Commit and Push") { apply(message) }.buttonStyle(.glassProminent).tint(
            Palette.tint
          )
          .disabled(message.allSatisfy(\.isWhitespace))
        }
      }.buttonStyle(.glass).controlSize(.large)
    }.padding(20).frame(width: 620, height: 490).disabled(busy).interactiveDismissDisabled(busy)
      .onAppear {
        message =
          "chore: update "
          + (update.names.count > 3
            ? "\(update.names.count) flake inputs" : update.names.joined(separator: ", "))
      }
  }
  private var patch: AttributedString {
    var result = AttributedString()
    for line in update.patch.split(separator: "\n", omittingEmptySubsequences: false) {
      var text = AttributedString(String(line) + "\n")
      text.foregroundColor =
        line.hasPrefix("+") ? Palette.green : line.hasPrefix("-") ? Palette.red : Palette.muted
      result += text
    }
    return result
  }
  private func apply(_ message: String?) {
    busy = true
    Task {
      do {
        try await Task.detached { try update.apply(message: message) }.value
        dismiss()
      } catch { self.error = String(describing: error) }
      busy = false
      reload()
    }
  }
}
