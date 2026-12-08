/// A kind of data, which colours a disk's treemap. The kinds and the names that
/// mark them come from disktree (MIT, `crates/disktree-core/src/classify.rs`),
/// with apps and the system added for whole disks.
public enum DiskCategory: String, CaseIterable, Sendable {
  case code, agentScratch, toolchain, synced, git, media, documents, cache, apps, system
  case other
  public var label: String {
    switch self {
    case .code: "Code"
    case .agentScratch: "Agent scratch"
    case .toolchain: "Toolchains"
    case .synced: "Synced"
    case .git: "Git"
    case .media: "Media"
    case .documents: "Documents"
    case .cache: "Cache"
    case .apps: "Apps"
    case .system: "System"
    case .other: "Other"
    }
  }
  /// An entry's kind inside a folder of kind `parent`: its name's, else its
  /// folder's, else, where no folder above it has a kind, that of its biggest
  /// entries with one (a folder holding mostly `.git` is git).
  public static func of(_ node: DiskNode, in parent: DiskCategory) -> DiskCategory {
    if node.kind == .rest { return parent }
    if let named = named(node.name) { return named }
    if parent != .other { return parent }
    return dominant(node, depth: 3) ?? .other
  }
  /// The kind of the biggest entry that has one, by its name or, `depth`
  /// folders down, by its own biggest entries.
  private static func dominant(_ node: DiskNode, depth: Int) -> DiskCategory? {
    node.children.lazy.filter { $0.kind != .rest }.compactMap { entry in
      named(entry.name) ?? (depth > 0 ? dominant(entry, depth: depth - 1) : nil)
    }.first
  }
  /// The kind a name alone says, if it says one.
  public static func named(_ name: String) -> DiskCategory? {
    let lower = name.lowercased()
    if lower.hasPrefix("onedrive - ") || lower.hasPrefix("dropbox (") { return .synced }
    if let category = names[lower] { return category }
    if let dot = lower.lastIndex(of: "."), dot != lower.startIndex {
      return extensions[String(lower[lower.index(after: dot)...])]
    }
    return nil
  }
  private static let names: [String: DiskCategory] = {
    var names: [String: DiskCategory] = [:]
    func add(_ category: DiskCategory, _ list: [String]) {
      for name in list { names[name] = category }
    }
    add(
      .code,
      [
        "src", "code", "projects", "repos", "dev", "work", "workspace", "workspaces",
        "github.com", "gitlab.com", "sites", "development",
      ])
    add(
      .agentScratch,
      [
        ".codex", ".claude", ".herdr", ".pi", ".cursor", ".aider", ".gemini", ".continue",
        ".windsurf", ".microsandbox", ".omp", ".agents", ".openai", "tries", "worktrees",
        "experiments", "scratch", "playground",
      ])
    add(
      .toolchain,
      [
        ".cargo", ".rustup", ".local", ".npm", ".pnpm-store", "pnpm", ".bun", ".deno", "go",
        ".gradle", ".m2", ".platformio", "mise", ".mise", ".pyenv", ".nvm", ".gem", "gem",
        ".rbenv", ".espressif", ".arduino15", ".config", ".vscode", ".zig", ".rye", ".conda",
        "anaconda3", "miniconda3", ".opam", ".ghcup", ".stack", ".julia", ".dotnet", ".android",
        ".sdkman", ".volta", ".yarn", ".java", ".nuget", "xcode", "coresimulator",
        // Added for whole disks.
        "nix", "opt", "homebrew", "developer",
      ])
    add(
      .synced,
      [
        "sync", "dropbox", "nextcloud", "google drive", "onedrive", "pclouddrive", "mega",
        ".stversions", "mobile documents", "cloudstorage", "iclouddrive",
      ])
    add(.git, [".git"])
    add(
      .media,
      [
        "pictures", "photos", "music", "videos", "movies", "steam", "steamlibrary", "steamapps",
        "emulation", "models", ".ollama", ".lmstudio", "games", "wineprefix",
      ])
    add(
      .documents,
      ["documents", "desktop", "downloads", "books", "notes", "obsidian", "public", "templates"])
    add(
      .cache,
      [
        ".cache", "cache", "caches", ".ccache", ".sccache", "_cacache", "__pycache__",
        "node_modules", "trash", ".trash", "tmp", ".tmp", "deriveddata", "ios devicesupport",
        "watchos devicesupport", "temp", "$recycle.bin", "npm-cache", "v3-cache", "inetcache",
        "d3dscache", "dxcache", "glcache", "crashdumps",
      ])
    add(.apps, ["applications", "apps", "flatpak", "snap"])
    add(
      .system,
      [
        "system", "library", "private", "var", "usr", "etc", "bin", "sbin", "boot", "lib", "lib64",
        "cores", "vm", "swap",
      ])
    return names
  }()
  private static let extensions: [String: DiskCategory] = {
    var extensions: [String: DiskCategory] = [:]
    for ext in [
      "jpg", "jpeg", "png", "heic", "gif", "raw", "dng", "mp4", "mov", "mkv", "avi", "mp3",
      "flac", "wav", "m4a", "aac", "gguf", "safetensors",
    ] { extensions[ext] = .media }
    for ext in ["app", "dmg", "iso", "pkg", "ipa", "apk", "xip"] { extensions[ext] = .apps }
    for ext in ["pdf", "doc", "docx", "xls", "xlsx", "key", "pages", "numbers", "epub"] {
      extensions[ext] = .documents
    }
    return extensions
  }()
}
