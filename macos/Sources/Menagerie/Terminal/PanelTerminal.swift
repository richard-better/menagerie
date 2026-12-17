import SwiftUI

/// A machine's shell in the window's panel, while the terminal is in focus. The
/// session outlives the view, so going back and returning resumes it.
struct PanelTerminal: View {
  /// The gap between the panel's edges and the text, the grid's own inset included.
  static let inset = 8 + TerminalGridView.inset
  var model: Model
  var target: TerminalID?
  private var session: TerminalSession? {
    if let target { model.terminals[target] } else { model.peerSession }
  }
  var body: some View {
    Group {
      if let session {
        TerminalPage(session: session).id(ObjectIdentifier(session))
          .padding(.horizontal, 8).padding(.bottom, 8)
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
          "No Shell", systemImage: "terminal",
          description: Text("This machine has no shell destination."))
      }
    }
    // The terminal keeps its own dark theme.
    .background(Color(nsColor: TerminalGridView.background))
    .environment(\.colorScheme, .dark)
    .onAppear { if let target { model.startTerminal(target) } }
  }
}
