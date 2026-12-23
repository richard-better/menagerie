import Foundation

public struct CommandResult: Sendable {
  public let status: Int32
  public let output: String
  public let errorOutput: String
  public init(status: Int32, output: String, errorOutput: String = "") {
    self.status = status
    self.output = output
    self.errorOutput = errorOutput
  }
  public func checked() throws -> String {
    guard status == 0 else {
      throw FleetError(
        !errorOutput.isEmpty ? errorOutput : output.isEmpty ? "Command failed (\(status))" : output)
    }
    return output
  }
}
