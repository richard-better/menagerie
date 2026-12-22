import UIKit

/// The app is laid out for portrait; only a machine's screen turns with the
/// phone.
final class Orientation: NSObject, UIApplicationDelegate {
  static var turns = false {
    didSet {
      for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
        for window in scene.windows {
          window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
        if !turns { scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) }
      }
    }
  }
  func application(
    _ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?
  ) -> UIInterfaceOrientationMask {
    Self.turns ? .allButUpsideDown : .portrait
  }
}
