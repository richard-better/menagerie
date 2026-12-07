import Foundation

/// What a machine is asked to do with its configuration.
public enum RebuildAction: Sendable, Equatable, Codable {
  /// Push the checkout, then build and switch to its branch.
  case sync
  /// Switch back to a generation the machine already has, building nothing.
  case rollback(to: UInt64)
  /// Build and switch to an older commit of the branch.
  case build(commit: String)
}

/// The shell script another machine runs for an action: it pulls its own
/// checkout of the configuration repo and switches to it, or switches back to
/// a generation. The machine needs nothing from the device that asks; the Mac
/// and the iPhone send the same script.
public enum RebuildScript {
  /// The flake attribute a machine builds.
  public static func attribute(sync: SyncConfiguration, machine: Machine, name: String) -> String {
    sync.flake ?? (sync.preset == .homeManager ? machine.ssh ?? name : name)
  }
  /// Fast-forwards the checkout in the current directory to origin's `branch`,
  /// refusing one that is mid-operation or on another branch.
  public static func pull(branch: String) -> String {
    let ref = shellQuote("refs/heads/" + branch)
    return """
      for marker in rebase-merge rebase-apply MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD sequencer index.lock; do
        test ! -e "$(git rev-parse --git-path "$marker")" || { echo "Git operation in progress: $marker"; exit 1; }
      done
      [ "$(git symbolic-ref --quiet HEAD)" = \(ref) ] || { echo 'Checkout is not on the configured branch'; exit 1; }
      git fetch origin \(ref) || exit 1
      git merge --ff-only FETCH_HEAD || exit 1
      """
  }
  /// Throws for an action the preset cannot do, or a commit that is no hash.
  public static func check(_ action: RebuildAction, preset: SyncConfiguration.Preset) throws {
    if case .build(let commit) = action, !Revision.isValid(commit) {
      throw FleetError("\(commit) is not a commit hash")
    }
    if case .build = action, preset == .custom {
      throw FleetError("Custom commands build only the branch")
    }
    if case .rollback = action, preset == .custom {
      throw FleetError("Custom commands have no rollback")
    }
  }
  /// The step's title in the log.
  public static func label(_ action: RebuildAction, name: String) -> String {
    switch action {
    case .sync: "Pull and switch \(name)"
    case .rollback(let generation): "Switch \(name) back to generation \(generation)"
    case .build(let commit): "Build and switch \(name) to \(commit.prefix(7))"
    }
  }
  /// The script machine `name` runs for `action`, from its checkout's directory.
  public static func remote(_ action: RebuildAction, fleet: Fleet, name: String) throws -> String {
    guard let machine = fleet.machines[name], let sync = machine.sync else {
      throw FleetError("No sync settings for \(name)")
    }
    try check(action, preset: sync.preset)
    var fragment = URLComponents()
    fragment.fragment = attribute(sync: sync, machine: machine, name: name)
    let target = "\"$flake\"" + shellQuote("#" + (fragment.percentEncodedFragment ?? ""))
    let rebuild: String
    switch (action, sync.preset) {
    case (.sync, .nixDarwin), (.build, .nixDarwin):
      rebuild = "sudo -n darwin-rebuild switch \(traced) --flake " + target
    case (.sync, .nixos), (.build, .nixos):
      rebuild = "sudo -n nixos-rebuild switch \(traced) --flake " + target
    case (.sync, .homeManager), (.build, .homeManager):
      // Home Manager does not say it is building, as the others do.
      rebuild =
        "echo 'Building the home configuration...'\n"
        + "home-manager switch \(traced) --flake " + target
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
    // A rollback switches generations and needs no checkout to stand in.
    var rev = "$(git rev-parse HEAD)"
    switch action {
    case .rollback: return rebuild
    case .build(let commit): rev = commit
    case .sync: break
    }
    // The pull gets a section of its own in the trace.
    return "cd \(shellPath(sync.repo ?? ".")) || exit 1\necho 'Pulling the checkout...'\n"
      + pull(branch: fleet.branch) + "\n" + flakeAssignment(rev: rev) + "\n" + rebuild
  }
  /// Has a rebuild log Nix's events, which give a trace its evaluation, builds
  /// and downloads; `JobLog` shows them as Nix would have printed them.
  public static let traced = "--log-format internal-json"
  /// Sets `$flake` to the checkout in the current directory at `rev`, a
  /// commit hash or a shell expression that prints one.
  public static func flakeAssignment(rev: String) -> String {
    #"""
    cd -P . || exit 1
    encoded=$(printf '%s' "$PWD" | od -An -v -tx1 | awk '{for(i=1;i<=NF;i++) if($i=="2f") printf "/"; else printf "%%%s",toupper($i)}') || exit 1
    flake="git+file://$encoded?rev=\#(rev)" || exit 1
    """#
  }
  /// Makes generation `number` of the NixOS system profile current again.
  public static func nixosGeneration(_ number: UInt64, sudo: String, nixEnv: String) -> String {
    let profile = "/nix/var/nix/profiles/system"
    return "\(sudo)\(nixEnv) -p \(profile) --switch-generation \(number) || exit 1\n"
      + "\(sudo)\(profile)/bin/switch-to-configuration switch"
  }
}
