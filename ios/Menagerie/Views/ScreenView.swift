import ScreenKit
import SwiftUI

/// A machine's screen over everything else. A bar at the bottom holds what it is
/// used with most, and the library's menu the rest. Closing it ends the
/// connection.
struct ScreenView: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.verticalSizeClass) private var height
  var screen: ScreenConnection
  @State private var keyboard = VNCKeyboardCapture()
  @State private var controls = VNCDesktopControls()
  /// Touch or trackpad, as last chosen, on whichever machine.
  @AppStorage("screenPointer") private var pointer = RemotePointerMode.direct
  var body: some View {
    Group {
      switch screen.phase {
      case .showing:
        RemoteDesktopView(
          session: screen.session, keyboardCapture: keyboard, isFullScreen: true,
          clipboardSynchronizer: screen.clipboard, initialPointerMode: pointer,
          hudMenuExtras: VNCHUDMenuExtras(display: { quality })
        )
        .desktopControls(controls)
        // On its side the phone has no height to spare: the bar floats there.
        .hudAccessory(
          docksToBottom: height == .regular, providesKeyboardButton: true,
          buttonStyle: { ScreenBar.style(width: $0, screen: screen, controls: controls) },
          behind: { _ in EmptyView() },
          beside: { style in
            ScreenBar(
              screen: screen, keyboard: keyboard, controls: controls,
              style: style, close: close)
          }
        )
        // Chosen in the bar or in the library's menu.
        .onChange(of: controls.pointerMode) { _, mode in pointer = mode }
        // The library keeps its bar clear of the edges and of the keyboard.
        .ignoresSafeArea()
        .tint(.white)
        // Behind the keyboard's round corners too.
        .presentationBackground(.black)
        // Whatever the app's appearance, the bar is over a black screen.
        .environment(\.colorScheme, .dark)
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
      screen.clipboard.invalidate()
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
