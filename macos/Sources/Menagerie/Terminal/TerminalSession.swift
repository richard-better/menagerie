import AppKit
import MenagerieCore
import Observation

@MainActor @Observable final class TerminalSession {
  @ObservationIgnored private weak var cachedView: TerminalGridView?
  /// Why the last paste was refused, shown as a banner until a paste succeeds.
  private(set) var pasteNotice: String?
  var view: TerminalGridView {
    if let cachedView { return cachedView }
    let view = TerminalGridView()
    view.transport = transport
    view.onPasteNotice = { [weak self] in self?.pasteNotice = $0 }
    cachedView = view
    return view
  }
  @ObservationIgnored let transport = PTYSession()
  @ObservationIgnored let destination: Command?
  static func command(machine: Machine, name: String, user: String? = nil) -> Command? {
    if Deployment.isLocal(name, machine) {
      guard user == nil else { return nil }
      let checkout = machine.sync?.repo.map(expandHome) ?? NSHomeDirectory()
      var isDirectory: ObjCBool = false
      let exists = FileManager.default.fileExists(atPath: checkout, isDirectory: &isDirectory)
      return Command(
        ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh", ["-l"],
        directory: exists && isDirectory.boolValue ? checkout : NSHomeDirectory())
    }
    guard let ssh = machine.ssh else { return nil }
    var arguments = ["-tt"]
    if let user {
      guard Machine.validSSHUser(user) else { return nil }
      arguments += ["-l", user]
    }
    return Command("/usr/bin/ssh", arguments + ["--", ssh])
  }
  init(shell: Command) {
    destination = shell
    transport.start(shell)
  }
  init(machine: Machine, name: String, user: String? = nil) {
    destination = Self.command(machine: machine, name: name, user: user)
    if let destination { transport.start(destination) }
  }
  deinit { transport.stop() }
}
