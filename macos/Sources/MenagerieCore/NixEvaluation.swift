import Foundation

public struct NixEvaluation: Sendable {
  let profile: NixProfile
  let repo: String
  let remoteRepo: String
  let output: String
  let build: String
  public let commit: String

  public init(fleet: Fleet, name: String, cancel: Cancellation) throws {
    guard let machine = fleet.machines[name], let sync = machine.sync,
      let profile = NixProfile(name, machine: machine), let repo = fleet.repoPath
    else { throw FleetError("Configure a checkout and a Nix sync preset first.") }
    self.profile = profile
    self.repo = repo
    remoteRepo = sync.repo ?? "."
    commit = try Runner.git(repo, ["rev-parse", "--verify", "HEAD^{commit}"], cancel: cancel)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard Revision.isValid(commit) else { throw FleetError("Invalid checkout revision.") }
    let attr = RebuildScript.attribute(sync: sync, machine: machine, name: name)
    guard attr.wholeMatch(of: /[a-zA-Z0-9_@.+-]+/) != nil else {
      throw FleetError("Unsupported flake output name.")
    }
    let group: String
    switch sync.preset {
    case .nixDarwin:
      group = "darwinConfigurations"
      build = "system"
    case .nixos:
      group = "nixosConfigurations"
      build = "config.system.build.toplevel"
    case .homeManager:
      group = "homeConfigurations"
      build = "activationPackage"
    case .custom: throw FleetError("Custom commands cannot be previewed.")
    }
    output = group + ".\"" + attr + "\""
  }

  private static let flags = [
    "--extra-experimental-features", "nix-command flakes", "--option",
    "allow-import-from-derivation", "false", "--option", "accept-flake-config", "false",
  ]

  public func plan(cancel: Cancellation) throws -> Plan {
    let dir = profile.ssh == nil ? shellQuote(repo) : shellPath(remoteRepo)
    let script = """
      cd \(dir)
      git cat-file -e \(commit)^{commit} 2>/dev/null || { echo 'This checkout does not have commit \(commit.prefix(8)) yet.' >&2; exit 1; }
      \(RebuildScript.flakeAssignment(rev: commit))
      exec nix \(Self.flags.map(shellQuote).joined(separator:" ")) build --dry-run --no-link --no-write-lock-file "$flake"\(shellQuote("#" + output + "." + build)) 2>&1
      """
    let data = try profile.run(script, cancel: cancel, timeout: 180)
    return try Plan(String(decoding: data, as: UTF8.self), commit: commit)
  }

  public struct Plan: Sendable {
    public let commit: String
    public let builds: [String]
    public let downloads: [String]
    public let transfer: String?
    public let notes: [String]
    public var hasUnclassifiedOutput: Bool {
      builds.isEmpty && downloads.isEmpty && !notes.isEmpty
    }
    init(_ text: String, commit: String) throws {
      self.commit = commit
      var builds = [String]()
      var downloads = [String]()
      var notes = [String]()
      var fetching: Bool?
      var transfer: String?
      for raw in text.split(separator: "\n") {
        let line = String(raw).replacing(/\x1B\[[0-9;]*m/, with: "").trimmingCharacters(
          in: .whitespaces)
        if line.contains("will be built") {
          fetching = false
        } else if line.contains("will be fetched") {
          fetching = true
          if let start = line.firstIndex(of: "("), let end = line.lastIndex(of: ")"), start < end {
            transfer = String(line[line.index(after: start)..<end])
          }
        } else if line.hasPrefix("/nix/store/"), let fetching {
          if fetching { downloads.append(line) } else { builds.append(line) }
        } else if !line.isEmpty {
          notes.append(line)
        }
      }
      guard fetching == nil || !builds.isEmpty || !downloads.isEmpty else {
        throw FleetError("Unrecognized Nix build plan.")
      }
      self.builds = builds
      self.downloads = downloads
      self.transfer = transfer
      self.notes = notes
    }
  }

  public struct Option: Decodable, Identifiable, Sendable {
    public let id: String
    public let value: String
    public let files: [String]
    public let type: String
    public let declarations: [String]
  }

  public func options(cancel: Cancellation) throws -> [Option] {
    guard let nix = flakeTool("nix") else { throw FleetError("Nix is unavailable on this Mac.") }
    var url = URLComponents()
    url.scheme = "git+file"
    url.host = ""
    url.path = repo
    url.query = "rev=" + commit
    url.fragment = output + ".options"
    guard let target = url.string else { throw FleetError("Invalid flake URL.") }
    let command = Command(
      nix,
      Self.flags + [
        "eval", "--no-write-lock-file", "--json", target,
        "--apply", Self.inspect,
      ], timeout: 180)
    let data = try NixProfile.capture(command, cancel: cancel)
    return try JSONDecoder().decode([Option].self, from: data).filter { !Commit.looksSecret($0.id) }
  }

  // Never serialize free-form option values such as scripts, environment variables or keys.
  static let inspect = #"""
    options:
    let
      walk = depth: prefix: set:
        builtins.concatMap (name:
          let id = if prefix == "" then name else prefix + "." + name;
              opt = builtins.getAttr name set;
              read = builtins.tryEval (
                if !builtins.isAttrs opt then []
                else if opt._type or "" == "option" then
                  if !(opt.isDefined or false) then [] else
                  let v = opt.value;
                      value = if builtins.isBool v then (if v then "true" else "false")
                        else if builtins.isInt v then toString v
                        else if builtins.isList v then "List · " + toString (builtins.length v)
                        else if builtins.isString v && v == "" then "\"\""
                        else if builtins.elem id [ "system.stateVersion" "home.stateVersion" "time.timeZone" "networking.hostName" ] then toString v
                        else builtins.typeOf v;
                      row = {
                        inherit id value;
                        type = opt.type.name or (builtins.typeOf v);
                        files = map toString (opt.files or []);
                        declarations = map toString (opt.declarations or []);
                      };
                  in builtins.deepSeq row [ row ]
                else if depth > 0 then walk (depth - 1) id opt else []);
          in if builtins.match ".*(password|secret|token|credential|privatekey).*" (builtins.replaceStrings
            ["A" "B" "C" "D" "E" "F" "G" "H" "I" "J" "K" "L" "M" "N" "O" "P" "Q" "R" "S" "T" "U" "V" "W" "X" "Y" "Z"] ["a" "b" "c" "d" "e" "f" "g" "h" "i" "j" "k" "l" "m" "n" "o" "p" "q" "r" "s" "t" "u" "v" "w" "x" "y" "z"] id) != null || name == "_module"
            then [] else if read.success then read.value else []
        ) (builtins.attrNames set);
    in walk 12 "" options
    """#
}
