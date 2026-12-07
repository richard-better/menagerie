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
  public enum Action: Sendable, Equatable, Codable {
    /// Push the checkout, then build and switch to its branch.
    case sync
    /// Switch back to a generation the machine already has, building nothing.
    case rollback(to: UInt64)
    /// Build and switch to an older commit of the branch.
    case build(commit: String)
  }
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
    output: @escaping @Sendable (String) -> Void
  ) throws {
    try CheckoutMutation.run(repos: steps.flatMap(\.checkouts), cancel: cancel) {
      try runUnlocked(
        steps, cancel: cancel, remote: remote, shell: shell, signIn: signIn, output: output)
    }
  }
  private static func runUnlocked(
    _ steps: [DeploymentStep], cancel: Cancellation, remote: Remote.Observer,
    shell: (String) -> Remote.Shell, signIn: @escaping @Sendable (URL?) -> Void,
    output: @escaping @Sendable (String) -> Void
  ) throws {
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
          output: output)
        continue
      }
      if step.administrator {
        _ = try Administrator.run(step.command, cancel: cancel, output: output).checked()
        continue
      }
      // Tailscale may hold a connection the step makes for a sign-in; the
      // step waits for it.
      let watch = SignInWatch(report: signIn)
      defer { watch.finish() }
      _ = try Runner.run(
        step.command, standardOutput: watch.standardOutput, standardError: watch.standardError,
        cancel: cancel, output: output
      ).checked()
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
  /// Sets `$flake` to the checkout in the current directory at `rev`, a
  /// commit hash or a shell expression that prints one.
  static func remoteFlakeAssignment(rev: String) -> String {
    #"""
    cd -P . || exit 1
    encoded=$(printf '%s' "$PWD" | od -An -v -tx1 | awk '{for(i=1;i<=NF;i++) if($i=="2f") printf "/"; else printf "%%%s",toupper($i)}') || exit 1
    flake="git+file://$encoded?rev=\#(rev)" || exit 1
    """#
  }
  public static func plan(_ action: Action, fleet: Fleet, name: String) throws -> [DeploymentStep] {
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
    let attr = sync.flake ?? (sync.preset == .homeManager ? machine.ssh ?? name : name)
    let ref = shellQuote("refs/heads/" + fleet.branch)
    let pull = """
      for marker in rebase-merge rebase-apply MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD sequencer index.lock; do
        test ! -e "$(git rev-parse --git-path "$marker")" || { echo "Git operation in progress: $marker"; exit 1; }
      done
      [ "$(git symbolic-ref --quiet HEAD)" = \(ref) ] || { echo 'Checkout is not on the configured branch'; exit 1; }
      git fetch origin \(ref) || exit 1
      git merge --ff-only FETCH_HEAD || exit 1
      """
    if case .build(let commit) = action, !Revision.isValid(commit) {
      throw FleetError("\(commit) is not a commit hash")
    }
    if case .build = action, sync.preset == .custom {
      throw FleetError("Custom commands build only the branch")
    }
    var builds = true
    if case .rollback = action { builds = false }
    if local && (sync.preset == .nixDarwin || sync.preset == .nixos) {
      let dir = expandHome(repo)
      let program =
        "/run/current-system/sw/bin/"
        + (sync.preset == .nixDarwin ? "darwin-rebuild" : "nixos-rebuild")
      var command: Command
      switch action {
      case .sync, .build:
        steps.append(
          DeploymentStep(
            label: "Pull this Mac's checkout",
            command: Command(
              "/bin/sh", ["-c", "cd \(shellQuote(dir)) || exit 1\n" + pull], timeout: 300),
            checkouts: [dir]))
        var commit: String?
        if case .build(let hash) = action { commit = hash }
        let url = flakeURL(path: dir, branch: fleet.branch, attribute: attr, rev: commit)
        command = Command(program, ["switch", "--flake", url], timeout: rebuildTimeout)
      case .rollback(let generation) where sync.preset == .nixDarwin:
        command = Command(
          program, ["--switch-generation", String(generation)], timeout: rebuildTimeout)
      case .rollback(let generation):
        command = Command(
          "/bin/sh",
          [
            "-c",
            nixosGeneration(
              generation, sudo: "", nixEnv: "/run/current-system/sw/bin/nix-env"),
          ], timeout: rebuildTimeout)
      }
      steps.append(
        DeploymentStep(
          label: "Switch this Mac", command: command, administrator: true,
          checkouts: builds ? [dir] : []))
      return steps
    }
    var fragment = URLComponents()
    fragment.fragment = attr
    let target = "\"$flake\"" + shellQuote("#" + (fragment.percentEncodedFragment ?? ""))
    let rebuild: String
    switch (action, sync.preset) {
    case (.sync, .nixDarwin), (.build, .nixDarwin):
      rebuild = "sudo -n darwin-rebuild switch --flake " + target
    case (.sync, .nixos), (.build, .nixos):
      rebuild = "sudo -n nixos-rebuild switch --flake " + target
    case (.sync, .homeManager), (.build, .homeManager):
      rebuild = "home-manager switch --flake " + target
    case (.sync, .custom), (.build, .custom): rebuild = "(\n" + (sync.command ?? "") + "\n)"
    case (.rollback(let generation), .nixDarwin):
      rebuild = "sudo -n darwin-rebuild --switch-generation \(generation)"
    case (.rollback(let generation), .nixos):
      rebuild = nixosGeneration(generation, sudo: "sudo -n ", nixEnv: "nix-env")
    case (.rollback(let generation), .homeManager):
      // A generation's own activation makes it current again.
      rebuild = "\"$HOME\"/.local/state/nix/profiles/home-manager-\(generation)-link/activate"
    case (.rollback, .custom): throw FleetError("Custom commands have no rollback")
    }
    var rev = "$(git rev-parse HEAD)"
    if case .build(let commit) = action { rev = commit }
    // A rollback switches generations and needs no checkout to stand in.
    let script =
      builds
      ? "cd \(shellPath(repo)) || exit 1\n" + pull + "\n" + remoteFlakeAssignment(rev: rev)
        + "\n" + rebuild
      : rebuild
    // On another machine the script runs on its own there, so it outlives
    // the connection and the app; on this Mac it runs under the app.
    let command = Command(
      local ? "/bin/sh" : "/usr/bin/true", local ? ["-lc", script] : [], timeout: rebuildTimeout)
    let remote = local ? nil : RemoteScript(ssh: machine.ssh!, script: script)
    let label =
      switch action {
      case .sync: "Pull and switch \(name)"
      case .rollback(let generation): "Switch \(name) back to generation \(generation)"
      case .build(let commit): "Build and switch \(name) to \(commit.prefix(7))"
      }
    steps.append(
      DeploymentStep(
        label: label, command: command, checkouts: builds && local ? [expandHome(repo)] : [],
        remote: remote))
    return steps
  }
  /// Makes generation `number` of the NixOS system profile current again.
  private static func nixosGeneration(_ number: UInt64, sudo: String, nixEnv: String) -> String {
    let profile = "/nix/var/nix/profiles/system"
    return "\(sudo)\(nixEnv) -p \(profile) --switch-generation \(number) || exit 1\n"
      + "\(sudo)\(profile)/bin/switch-to-configuration switch"
  }
}
