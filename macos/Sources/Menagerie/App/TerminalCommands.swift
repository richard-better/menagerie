import SwiftUI

/// Text size for the terminal in the key window, in the View menu as in Terminal.
struct TerminalCommands: Commands {
  @FocusedValue(\.terminalSession) private var session
  var body: some Commands {
    CommandGroup(after: .toolbar) {
      Divider()
      Button("Bigger") { session?.view.zoomIn(nil) }
        .keyboardShortcut("+").disabled(session == nil)
      Button("Smaller") { session?.view.zoomOut(nil) }
        .keyboardShortcut("-").disabled(session == nil)
      Button("Actual Size") { session?.view.zoomReset(nil) }
        .keyboardShortcut("0").disabled(session == nil)
    }
  }
}
