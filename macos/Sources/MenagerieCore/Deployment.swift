import Darwin
import Foundation

public struct DeploymentStep: Sendable, Equatable {
  public var label: String
  public var command: Command
  public var administrator: Bool = false
  public var checkouts: [String] = []
  public var pushRepo: String?
  public var pushBranch: String?
  /// A script to run on another machine, on its own there, in place of `command`.
  public var remote: RemoteScript?
}
public struct RemoteScript: Sendable, Equatable {
  public var ssh: String
  public var script: String
}
public enum Deployment {
  public typealias Action = RebuildAction
  /// This Mac's name up to the first dot, as the kernel has it. Unlike
  /// `ProcessInfo.hostName`, it asks no DNS server, which can take seconds.
  public static let hostname: String = {
    var name = [CChar](repeating: 0, count: Int(MAXHOSTNAMELEN) + 1)
    guard gethostname(&name, name.count - 1) == 0 else { return "" }
    return String(cString: name).components(separatedBy: ".")[0]
  }()
  /// Whether `machine` is the Mac the app runs on: it carries this Mac's name,
  /// or its agent is on loopback. A loopback agent with an SSH destination is
  /// a forwarded port, so that machine stays remote.
  public static func isLocal(
    _ name: String, _ machine: Machine, hostname: String = Deployment.hostname
  ) -> Bool {
    if name.lowercased() == hostname.lowercased() { return true }
    guard machine.ssh == nil else { return false }
    let host = machine.agent.flatMap(URL.init(string:))?.host?.lowercased()
    var address = in_addr()
    let ipv4Loopback =
      host.map {
        inet_pton(AF_INET, $0, &address) == 1 && UInt32(bigEndian: address.s_addr) >> 24 == 127
      } ?? false
    return host == "localhost" || host == "[::1]" || host == "::1" || ipv4Loopback
  }
  /// How long a rebuild may take, in time awake.
  public static let rebuildTimeout: TimeInterval = 3600
  public static func run(
    _ steps: [DeploymentStep], cancel: Cancellation, remote: Remote.Observer = Remote.Observer(),
    shell: (String) -> Remote.Shell = Remote.ssh,
    signIn: @escaping @Sendable (URL?) -> Void = { _ in },
    stamped: (@Sendable (String, Date) -> Void)? = nil,
    output: @escaping @Sendable (String) -> Void
  ) throws {
    // A remote rebuild uses only its own checkout. Serialize the push on
    // this Mac, then let other machines push while the rebuild runs.
    let remoteBuild = steps.last?.remote != nil
    let local = steps.dropLast(remoteBuild ? 1 : 0)
    let waiting = { output("Waiting for the local checkout…\n") }
    try CheckoutMutation.run(
      repos: local.flatMap(\.checkouts), cancel: cancel, onWait: remoteBuild ? waiting : nil
    ) {
      try execute(local)
    }
    try execute(steps.dropFirst(local.count))

    func execute(_ steps: ArraySlice<DeploymentStep>) throws {
      for step in steps {
        guard !cancel.isCancelled else { throw FleetError("Cancelled") }
        output("▸ " + step.label + "\n")
        if let repo = step.pushRepo, let branch = step.pushBranch {
          try Commit.pushCheckout(repo: repo, branch: branch, cancel: cancel, output: output)
          continue
        }
        if let script = step.remote {
          try Remote.run(
            script: script.script, job: RemoteJob(ssh: script.ssh), shell: shell(script.ssh),
            timeout: rebuildTimeout, cancel: cancel, observer: remote, signIn: signIn,
            stamped: stamped, output: output)
          continue
        }
        // A step on this Mac runs the build itself, which may print anything, so
        // no sign-in link is taken from it: only another machine's connection,
        // above, can be held by Tailscale.
        let result =
          try step.administrator
          ? Administrator.run(step.command, cancel: cancel, output: output)
          : Runner.run(step.command, cancel: cancel, output: output)
        _ = try result.checked()
      }
    }
  }
  public static func flakeURL(
    path: String, branch: String, attribute: String, rev: String? = nil
  ) -> String {
    var url = URLComponents()
    url.scheme = "git+file"
    url.host = ""
    url.path = URL(fileURLWithPath: expandHome(path)).standardizedFileURL.path
    url.queryItems =
      [URLQueryItem(name: "ref", value: "refs/heads/" + branch)]
      + (rev.map { [URLQueryItem(name: "rev", value: $0)] } ?? [])
    url.fragment = attribute
    return url.string!
  }
  /// The steps of `action`. `plugins` are the owner's sync plugins turned on here.
  public static func plan(
    _ action: Action, fleet: Fleet, name: String, plugins: [String: SyncPlugin] = [:]
  ) throws -> [DeploymentStep] {
    guard let machine = fleet.machines[name], let sync = machine.sync else {
      throw FleetError("No sync settings for \(name)")
    }
    let local = isLocal(name, machine)
    guard local || machine.ssh != nil else { throw FleetError("\(name) has no SSH destination") }
    var steps: [DeploymentStep] = []
    if action == .sync, let repo = fleet.repoPath {
      steps.append(
        DeploymentStep(
          label: "Push checkout commits (uncommitted changes stay behind)",
          command: Command("/usr/bin/true"), checkouts: [repo], pushRepo: repo,
          pushBranch: fleet.branch))
    }
    let repo = sync.repo ?? "."
    let attr = RebuildScript.attribute(sync: sync, machine: machine, name: name)
    let pull = RebuildScript.pull(branch: fleet.branch)
    let plugin = try RebuildScript.plugin(sync, from: plugins)
    let commands = try RebuildScript.steps(action, plugin: plugin)
    var builds = true
    if case .rollback = action { builds = false }
    if local, let plugin, let commands, plugin.definition.root {
      // What an account can edit should not run as root for it. Nix's own
      // programs are root's.
      guard sync.preset.isNix else {
        throw FleetError(
          "\(plugin.id) runs as root, which Menagerie does on this Mac only for Nix. Its commands can ask for root themselves."
        )
      }
      let dir = expandHome(repo)
      var values = [
        "branch": fleet.branch, "machine": name, "home": NSHomeDirectory(), "repo": dir,
      ]
      var commit: String?
      if case .build(let hash) = action { commit = hash }
      values["rev"] = commit
      if case .rollback(let generation) = action { values["generation"] = String(generation) }
      values["flake"] = flakeURL(path: dir, branch: fleet.branch, attribute: attr, rev: commit)
      if builds {
        steps.append(
          DeploymentStep(
            label: "Pull this Mac's checkout",
            command: Command(
              "/bin/sh", ["-c", "cd \(shellQuote(dir)) || exit 1\n" + pull], timeout: 300),
            checkouts: [dir]))
      }
      // Each command as it is, not wrapped in a script: a sudo rule of the
      // owner's can name it and save them the password.
      for words in try plugin.programs(commands, values: values) {
        steps.append(
          DeploymentStep(
            label: "Switch this Mac",
            command: Command(words[0], Array(words.dropFirst()), timeout: rebuildTimeout),
            administrator: true, checkouts: builds ? [dir] : []))
      }
      return steps
    }
    let script = try RebuildScript.remote(
      action, fleet: fleet, name: name, plugins: plugins)
    // On another machine the script runs on its own there, so it outlives
    // the connection and the app; on this Mac it runs under the app.
    let command = Command(
      local ? "/bin/sh" : "/usr/bin/true", local ? ["-lc", script] : [], timeout: rebuildTimeout)
    let remote = local ? nil : RemoteScript(ssh: machine.ssh!, script: script)
    let label = RebuildScript.label(action, name: name)
    steps.append(
      DeploymentStep(
        label: label, command: command, checkouts: builds && local ? [expandHome(repo)] : [],
        remote: remote))
    return steps
  }
}
