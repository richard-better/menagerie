import SwiftUI

/// A machine's shell in its own window. Closing the window ends the session.
struct TerminalWindow: View {
  static let id = "terminal"
  var model: Model
  var target: TerminalID
  var body: some View {
    Group {
      if let session = model.terminals[target] {
        TerminalPage(session: session).id(ObjectIdentifier(session))
          .overlay(alignment: .bottom) {
            if let notice = session.pasteNotice {
              Label(notice, systemImage: "exclamationmark.triangle.fill")
                .font(.callout).foregroundStyle(Palette.amber)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .glassEffect(.regular, in: .capsule)
                .padding(16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
          }
          .animation(.snappy, value: session.pasteNotice)
          .focusedSceneValue(\.terminalSession, session)
      } else {
        ContentUnavailableView(
          "Session Ended", systemImage: "terminal",
          description: Text("The fleet file changed, so this shell was closed."))
      }
    }
    .frame(minWidth: 480, minHeight: 280)
    // The terminal keeps its own dark theme, title bar included.
    .background(Color(nsColor: TerminalGridView.background))
    .toolbarBackground(Color(nsColor: TerminalGridView.background), for: .windowToolbar)
    .preferredColorScheme(.dark)
    .navigationTitle(target.title(in: model.fleet))
    .navigationSubtitle("Terminal")
    .onAppear {
      model.detachedTerminals.insert(target)
      model.startTerminal(target)
    }
    .onDisappear {
      model.detachedTerminals.remove(target)
      model.closeTerminal(target)
    }
  }
}
