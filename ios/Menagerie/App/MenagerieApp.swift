import SwiftUI

@main struct MenagerieApp: App {
  @State private var store = FleetStore()
  var body: some Scene {
    WindowGroup {
      FleetList().environment(store).tint(Palette.tint)
    }
  }
}
