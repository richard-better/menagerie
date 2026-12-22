import ScreenKit
import SwiftUI

/// A machine's screen over everything else, with the library's own controls
/// for the keyboard, the pointer and zooming. Closing it ends the connection.
struct ScreenView: View {
  @Environment(\.dismiss) private var dismiss
  var screen: ScreenConnection
  var body: some View {
    Group {
      switch screen.phase {
      case .showing:
        RemoteDesktopView(
          session: screen.session, isFullScreen: true,
          hudMenuExtras: VNCHUDMenuExtras(display: { quality })
        )
        .background(.black)
        .tint(.white)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
      case .signIn(let refused):
        ScreenSignIn(screen: screen, refused: refused, close: close)
      case .connecting:
        waiting { ProgressView("Connecting to \(screen.machine)…").tint(.white) }
      case .failed(let why):
        waiting {
          ContentUnavailableView {
            Label("Can’t Show the Screen", systemImage: "display.trianglebadge.exclamationmark")
          } description: {
            Text(why)
          } actions: {
            Button("Try Again") { screen.start() }.buttonStyle(.glassProminent).tint(Palette.tint)
          }
        }
      case .ended:
        Color.black.ignoresSafeArea()
      }
    }
    .onAppear {
      Orientation.turns = true
      // A connection has to outlast a look at the picture.
      UIApplication.shared.isIdleTimerDisabled = true
      screen.session.userDisconnectHandler = { close() }
      screen.start()
    }
    .onDisappear {
      Orientation.turns = false
      UIApplication.shared.isIdleTimerDisabled = false
      screen.end()
    }
    .onChange(of: screen.phase) { _, phase in if phase == .ended { dismiss() } }
  }
  private var quality: some View {
    Toggle(
      "High Performance", systemImage: "bolt",
      isOn: Binding(get: { screen.highPerformance }, set: { screen.highPerformance = $0 }))
  }
  private func waiting(@ViewBuilder _ content: () -> some View) -> some View {
    content().foregroundStyle(.white)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color.black.ignoresSafeArea())
      .overlay(alignment: .topLeading) {
        Button("Close", systemImage: "xmark", action: close)
          .labelStyle(.iconOnly).buttonStyle(.glass).controlSize(.large).padding(16)
      }
      .environment(\.colorScheme, .dark)
  }
  private func close() {
    screen.end()
    dismiss()
  }
}
