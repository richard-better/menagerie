import ScreenKit
import SwiftUI

/// Another machine's screen in the window's panel. Going back ends the
/// connection.
struct ScreenPanel: View {
  var screen: ScreenConnection
  var body: some View {
    Group {
      switch screen.phase {
      case .showing:
        RemoteDesktopView(session: screen.session).hidesHUD(true)
          .overlay { ScreenInput(session: screen.session) }
      case .signIn(let refused): ScreenSignIn(screen: screen, refused: refused)
      case .connecting:
        ProgressView("Connecting to \(screen.machine)…")
      case .failed(let why):
        ContentUnavailableView {
          Label("Can’t Show the Screen", systemImage: "display.trianglebadge.exclamationmark")
        } description: {
          Text(why)
        } actions: {
          Button("Try Again", action: screen.start)
        }
      case .ended:
        ContentUnavailableView {
          Label("The Connection Ended", systemImage: "display")
        } actions: {
          Button("Connect Again", action: screen.start)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(nsColor: TerminalGridView.background))
    .environment(\.colorScheme, .dark)
  }
}
