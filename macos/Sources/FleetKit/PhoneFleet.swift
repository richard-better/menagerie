import Foundation

extension Fleet {
  /// The fleet as an iPhone reaches it. The Mac that owns the file reaches its
  /// own agent and services on loopback; from the phone that Mac is the one it
  /// paired with, or else the machine of that name on the tailnet.
  public func forPhone(_ pairing: Pairing? = nil) -> Fleet {
    var fleet = self
    for (name, var machine) in fleet.machines {
      if let ssh = machine.ssh {
        machine.ssh = pairing?.logins[ssh] ?? ssh
      } else {
        let reach = { (url: String) in Self.onTailnet(url, as: pairing?.host ?? name) }
        machine.agent = machine.agent.map(reach)
        machine.services = machine.services.map { service in
          var service = service
          service.url = reach(service.url)
          service.health = service.health.map(reach)
          return service
        }
      }
      fleet.machines[name] = machine
    }
    return fleet
  }
  private static func onTailnet(_ url: String, as name: String) -> String {
    guard var parts = URLComponents(string: url), let host = parts.host?.lowercased(),
      host == "localhost" || host == "::1" || host == "[::1]" || host.hasPrefix("127.")
    else { return url }
    parts.host = name
    return parts.string ?? url
  }
}
