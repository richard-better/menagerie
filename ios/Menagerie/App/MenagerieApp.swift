import SwiftUI

@main struct MenagerieApp: App {
  @UIApplicationDelegateAdaptor(Orientation.self) private var orientation
  @State private var store = FleetStore()
  var body: some Scene {
    WindowGroup {
      FleetList().modifier(TailscaleSignInPresenter()).environment(store).tint(Palette.tint)
    }
  }
}
