import SwiftUI

struct TerminalPage: NSViewRepresentable {
  let session: TerminalSession
  func makeNSView(context: Context) -> TerminalGridView { session.view }
  func updateNSView(_ nsView: TerminalGridView, context: Context) {}
}
