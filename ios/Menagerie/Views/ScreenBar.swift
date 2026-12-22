import ScreenKit
import SwiftUI

/// What a screen is used with most, as icons in the library's own bar. Its menu
/// follows at the end, with everything else.
struct ScreenBar: View {
  var screen: ScreenConnection
  var keyboard: VNCKeyboardCapture
  var controls: VNCDesktopControls
  var style: VNCHUDButtonStyle
  var close: () -> Void
  /// Every button, the library's menu among them, in the width there is.
  static func style(width: CGFloat) -> VNCHUDButtonStyle {
    VNCHUDButtonStyle(size: CGSize(width: min(54, width / 7), height: 48), symbolPointSize: 18)
  }
  var body: some View {
    let clipboard = screen.clipboard
    let typing = keyboard.softwareKeyboardRequested
    let trackpad = controls.pointerMode == .trackpad
    HStack(spacing: 0) {
      Button(action: close) { icon("xmark") }
        .accessibilityLabel("Close the screen")
      Button {
        keyboard.capture()
        keyboard.softwareKeyboardRequested.toggle()
      } label: {
        icon(typing ? "keyboard.chevron.compact.down" : "keyboard")
      }
      .accessibilityLabel(typing ? "Hide Keyboard" : "Show Keyboard")
      Button {
        controls.setPointerMode(trackpad ? .direct : .trackpad)
      } label: {
        icon(trackpad ? "rectangle.and.hand.point.up.left" : "hand.point.up.left")
      }
      .accessibilityLabel("Pointer").accessibilityValue(trackpad ? "Trackpad" : "Touch")
      Menu {
        Button("Send Clipboard to \(screen.machine)", systemImage: "square.and.arrow.up") {
          clipboard.sendClipboard()
        }
        Button("Get Clipboard from \(screen.machine)", systemImage: "square.and.arrow.down") {
          clipboard.getClipboard()
        }
        .disabled(!clipboard.canGetClipboard)
      } label: {
        icon("doc.on.clipboard")
      }
      .accessibilityLabel("Clipboard")
      VNCRemoteCommandsMenu(controls: controls)
        .labelStyle(ScreenBarLabelStyle(style: style))
      if screen.session.canSelectRemoteDisplay {
        Menu {
          Picker("Display", selection: display) {
            ForEach(screen.session.remoteDisplays.enumerated(), id: \.element.id) { index, item in
              Text("Display \(index + 1)").tag(Optional(item.id))
            }
          }
        } label: {
          icon("display.2")
        }
        .accessibilityLabel("Displays")
      }
    }
    .buttonStyle(.plain).foregroundStyle(.primary)
  }
  private var display: Binding<UInt32?> {
    Binding {
      screen.session.selectedRemoteDisplayID
    } set: {
      if let id = $0 { screen.session.selectRemoteDisplay(id: id) }
    }
  }
  private func icon(_ name: String) -> some View {
    Label("", systemImage: name).labelStyle(ScreenBarLabelStyle(style: style))
  }
}
