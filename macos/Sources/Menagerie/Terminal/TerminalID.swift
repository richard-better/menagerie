import MenagerieCore

/// Nil uses the fleet destination unchanged, including any OpenSSH alias.
struct TerminalID: Hashable, Codable {
  let name: String
  let user: String?

  init(_ name: String, user: String? = nil) {
    self.name = name
    self.user = user
  }

  func title(in fleet: Fleet?) -> String {
    guard let machine = fleet?.machines[name], !Deployment.isLocal(name, machine),
      let ssh = machine.ssh
    else { return name }
    return user.map { "\($0)@\(name)" } ?? (ssh.contains("@") ? ssh : name)
  }
}
