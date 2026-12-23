import FleetKit
import ScreenKit

/// A screen a machine shares now. The demo's needs no account; any other asks
/// for the machine's own.
struct SharedScreen {
  var address: ScreenAddress
  var account: ScreenCredentials?
}
