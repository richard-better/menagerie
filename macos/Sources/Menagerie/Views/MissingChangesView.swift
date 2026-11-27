import SwiftUI

/// The commits in your checkout that the selected machine was not built from.
struct MissingChangesView: View {
  var text: String?
  var body: some View {
    if let text, !text.isEmpty {
      ScrollView {
        Text(text).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    } else {
      ContentUnavailableView(
        "No Missing Commits", systemImage: "checkmark.circle",
        description: Text("This machine has every commit Menagerie knows about."))
    }
  }
}
