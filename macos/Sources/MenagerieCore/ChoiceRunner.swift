import FleetKit
import Foundation

extension ChoiceRunner {
  /// Reaches the plugin's machine as the Mac does: this Mac, or over SSH.
  public init(_ plugin: ChoicePlugin, fleet: Fleet) throws {
    guard let machine = fleet.machines[plugin.machine] else {
      throw FleetError("\(plugin.machine) is not in the fleet any more")
    }
    if Deployment.isLocal(plugin.machine, machine) {
      self.init { input in
        try Runner.run(
          Command("/bin/sh", ["-c", Self.shell], input: Data(input.utf8), timeout: Self.timeout))
      }
    } else if let ssh = machine.ssh {
      self.init { try Runner.run(Remote.ssh(ssh)(Self.shell, Data($0.utf8), Self.timeout)) }
    } else {
      throw FleetError("\(plugin.machine) has no SSH destination")
    }
  }
}
