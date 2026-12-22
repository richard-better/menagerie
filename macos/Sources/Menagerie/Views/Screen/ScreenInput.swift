import ScreenKit
import SwiftUI

struct ScreenInput: NSViewRepresentable {
  var session: VNCSession
  func makeNSView(context: Context) -> ScreenInputView { ScreenInputView(session: session) }
  func updateNSView(_ view: ScreenInputView, context: Context) {}
}
