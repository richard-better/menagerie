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
  /// The plugin that syncs with `sync`: Menagerie's own, or one of `plugins`,
  /// the owner's that are turned on here. Nil for a custom command.
  public static func plugin(_ sync: SyncConfiguration, from plugins: [String: SyncPlugin]) throws
    -> SyncPlugin?
  {
    let id = sync.preset.rawValue
    if sync.preset == .custom { return nil }
    guard let plugin = SyncPlugin.builtIn[id] ?? plugins[id] else {
      throw FleetError(
        "There is no sync plugin “\(id)” turned on here. The Mac has them in Settings.")
    }
    return plugin
  }
  /// The commands `sync` has for `action`; nil for a custom command. Throws for
  /// an action it cannot do, or a commit that is no hash.
  public static func steps(_ action: RebuildAction, plugin: SyncPlugin?) throws -> [[String]]? {
    if case .build(let commit) = action, !Revision.isValid(commit) {
      throw FleetError("\(commit) is not a commit hash")
    }
    if let plugin { return try plugin.steps(action) }
    switch action {
    case .sync: return nil
    case .build: throw FleetError("Custom commands build only the branch")
    case .rollback: throw FleetError("Custom commands have no rollback")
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
  public static func remote(
    _ action: RebuildAction, fleet: Fleet, name: String, plugins: [String: SyncPlugin] = [:]
  ) throws -> String {
    guard let machine = fleet.machines[name], let sync = machine.sync else {
      throw FleetError("No sync settings for \(name)")
    }
    let plugin = try plugin(sync, from: plugins)
    let steps = try steps(action, plugin: plugin)
    var fragment = URLComponents()
    fragment.fragment = attribute(sync: sync, machine: machine, name: name)
    var values = [
      "branch": shellQuote(fleet.branch), "machine": shellQuote(name), "home": "\"$HOME\"",
      "repo": "\"$PWD\"", "rev": "\"$rev\"",
      "flake": "\"$flake\"" + shellQuote("#" + (fragment.percentEncodedFragment ?? "")),
    ]
    if case .rollback(let generation) = action { values["generation"] = String(generation) }
    let commands =
      if let plugin, let steps { try plugin.shell(steps, values: values) } else {
        "(\n" + (sync.command ?? "") + "\n)"
      }
    // A rollback switches generations and needs no checkout to stand in.
    var rev = "$(git rev-parse HEAD)"
    switch action {
    case .rollback: return commands
    case .build(let commit): rev = commit
    case .sync: break
    }
    // The pull gets a section of its own in the trace.
    let prepared =
      "cd \(shellPath(sync.repo ?? ".")) || exit 1\necho 'Pulling the checkout...'\n"
      + pull(branch: fleet.branch) + "\n" + flakeAssignment(rev: rev) + "\n"
    if sync.preset.isNix { return prepared + commands }
    // What is not committed is deployed too, unless the plugin goes by the
    // commit, and the record must not claim otherwise.
    let dirty = plugin?.definition.anyCommit == true ? "" : "$(git status --porcelain)"
    return prepared + "rev=\(rev) || exit 1\ndirty=\(dirty) || exit 1\n" + commands + " || exit\n"
      + recordDeployed
  }
  /// Leaves the commit in `$rev` for the machine's agent, which has no other way
  /// to know it where Nix does not record it. The sync has worked by then, so a
  /// failure here is only said.
  static let recordDeployed = #"""
    state=${XDG_STATE_HOME:-$HOME/.local/state}/menagerie
    mkdir -p "$state" && echo "$rev${dirty:+-dirty}" >"$state/deployed" || echo 'Could not record the commit for the agent'
    """#
  /// Sets `$flake` to the checkout in the current directory at `rev`, a
  /// commit hash or a shell expression that prints one.
  public static func flakeAssignment(rev: String) -> String {
    #"""
    cd -P . || exit 1
    encoded=$(printf '%s' "$PWD" | od -An -v -tx1 | awk '{for(i=1;i<=NF;i++) if($i=="2f") printf "/"; else printf "%%%s",toupper($i)}') || exit 1
    flake="git+file://$encoded?rev=\#(rev)" || exit 1
    """#
  }
}
