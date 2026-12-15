import MenagerieCore

extension Model {
  var isRemote: Bool {
    guard let machine = fleet?.machines[selected] else { return false }
    return !Deployment.isLocal(selected, machine)
  }
  var defaultLogin: String? {
    guard let ssh = fleet?.machines[selected]?.ssh, let at = ssh.lastIndex(of: "@") else {
      return nil
    }
    return String(ssh[..<at])
  }
  var additionalLogins: [String] {
    guard isRemote, let machine = fleet?.machines[selected] else { return [] }
    let live = terminals.keys.filter { $0.name == selected }.compactMap(\.user)
    var seen = Set<String>()
    return (machine.sshUsers + live.sorted()).filter {
      $0 != defaultLogin && seen.insert($0).inserted
    }
  }
}
