import Foundation

/// Runs a choice's commands on its machine, however this device reaches it.
public struct ChoiceRunner: Sendable {
  public static let timeout: TimeInterval = 30
  /// What the machine runs, whichever its login shell is. The script goes in on
  /// stdin.
  public static let shell = "exec env -u __ETC_PROFILE_NIX_SOURCED sh -l -s"
  let run: @Sendable (_ input: String) async throws -> CommandResult
  public init(run: @escaping @Sendable (_ input: String) async throws -> CommandResult) {
    self.run = run
  }

  @concurrent public func callAsFunction(
    _ request: ChoiceRequest, _ plugin: ChoicePlugin
  ) async throws -> ChoiceList {
    // What was set is not to be believed: what the machine then says is.
    if case .choose(let option, let subject) = request {
      _ = try await checked(plugin.setScript(subject: subject, option: option))
    }
    return try await ChoiceList.parse(checked(plugin.listScript()))
  }
  private func checked(_ script: String) async throws -> String {
    let result = try await run(script)
    guard result.status == 0 else {
      let said = result.errorOutput.split(separator: "\n").last.map(String.init)
      throw FleetError(said.map { String($0.prefix(200)) } ?? "It failed (\(result.status))")
    }
    return result.output
  }
}

/// What is asked of a choice's machine.
public enum ChoiceRequest: Sendable, Equatable {
  case list
  case choose(option: String, subject: String)
}
