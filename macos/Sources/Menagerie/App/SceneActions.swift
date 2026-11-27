/// Scene actions only SwiftUI views can perform, handed to the status item once the
/// popover has appeared.
struct SceneActions {
  var openFleet: () -> Void
  var openSettings: () -> Void
}
