import AppKit
import MenagerieCore

@MainActor final class TerminalSession {
  private weak var cachedView: TerminalGridView?
  var view: TerminalGridView {
    if let cachedView { return cachedView }
    let view = TerminalGridView()
    view.transport = transport
    cachedView = view
    return view
  }
  let transport = PTYSession()
  let destination: Command?
  static func command(machine: Machine, name: String) -> Command? {
    if Deployment.isLocal(name, machine) {
      let checkout = machine.sync?.repo.map(expandHome) ?? NSHomeDirectory()
      var isDirectory: ObjCBool = false
      let exists = FileManager.default.fileExists(atPath: checkout, isDirectory: &isDirectory)
      return Command(
        ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh", ["-l"],
        directory: exists && isDirectory.boolValue ? checkout : NSHomeDirectory())
    }
    return machine.ssh.map { Command("/usr/bin/ssh", ["-tt", "--", $0]) }
  }
  init(machine: Machine, name: String) {
    destination = Self.command(machine: machine, name: name)
    if let destination { transport.start(destination) }
  }
  deinit { transport.stop() }
}
