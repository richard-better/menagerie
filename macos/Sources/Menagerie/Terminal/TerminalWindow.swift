import SwiftUI

/// A machine's shell in its own window. Closing the window ends the session.
struct TerminalWindow: View {
  static let id = "terminal"
  var model: Model
  var name: String
  var body: some View {
    Group {
      if let session = model.terminals[name] {
        TerminalPage(session: session).id(ObjectIdentifier(session))
      } else {
        ContentUnavailableView(
          "Session Ended", systemImage: "terminal",
          description: Text("The fleet file changed, so this shell was closed."))
      }
    }
    .frame(minWidth: 480, minHeight: 280)
    .navigationTitle(name)
    .navigationSubtitle("Terminal")
    .onAppear { model.startTerminal(name) }
    .onDisappear { model.closeTerminal(name) }
  }
}
