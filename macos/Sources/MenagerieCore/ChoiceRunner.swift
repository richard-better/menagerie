import FleetKit
import Foundation

/// Runs a choice's commands on its machine, this Mac or over SSH.
public struct ChoiceRunner: Sendable {
  static let timeout: TimeInterval = 30
  /// Both go in on stdin, past the machine's login shell, whichever it is.
  private static let shell = "exec env -u __ETC_PROFILE_NIX_SOURCED sh -l -s"
  let run: @Sendable (_ input: String) throws -> CommandResult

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
  init(run: @escaping @Sendable (_ input: String) throws -> CommandResult) { self.run = run }

  @concurrent public func list(_ plugin: ChoicePlugin) async throws -> ChoiceList {
    try ChoiceList.parse(checked(plugin.listScript()))
  }
  /// Sets `option`, and gives what the machine then says is so.
  @concurrent public func choose(
    _ option: String, for subject: String, _ plugin: ChoicePlugin
  ) async throws -> ChoiceList {
    _ = try checked(plugin.setScript(subject: subject, option: option))
    return try await list(plugin)
  }
  private func checked(_ script: String) throws -> String {
    let result = try run(script)
    guard result.status == 0 else {
      let said = result.errorOutput.split(separator: "\n").last.map(String.init)
      throw FleetError(said.map { String($0.prefix(200)) } ?? "It failed (\(result.status))")
    }
    return result.output
  }
}
