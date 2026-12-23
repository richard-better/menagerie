import Foundation

/// Where a job's time went: its steps, and inside a rebuild the evaluation,
/// each build and download, and each section of the activation, as spans on
/// one timeline.
public struct Trace: Sendable, Codable, Equatable {
  public struct Span: Sendable, Codable, Equatable, Identifiable {
    public enum Kind: String, Sendable, Codable {
      /// One of the job's steps, such as pushing the checkout.
      case step
      /// A part of a step a tool announced, such as `setting up launchd services...`.
      case section
      /// Nix evaluating the configuration.
      case evaluation
      /// Nix fetching something while it evaluates, such as a flake input.
      case fetch
      /// Nix building and downloading what the configuration needs.
      case realisation
      case build
      /// A phase of a build, such as `buildPhase`.
      case phase
      /// Nix asking binary caches which paths they have, together.
      case cacheQueries
      /// The paths downloaded from a binary cache, together.
      case downloads
      case download
      /// Work a sync timed itself, of the kind in `work`.
      case task
    }
    /// The kinds of work a sync can say it does, whatever its tool.
    public enum Work: String, Sendable, Codable, CaseIterable {
      case download, build, deploy, check, other
    }
    /// Its position in `spans`.
    public var id: Int
    public var parent: Int?
    public var kind: Kind
    /// For a `task`; nil in others.
    public var work: Work?
    public var name: String
    /// What the tool said in full, such as the derivation built.
    public var detail: String?
    public var start: Date
    /// Nil while it runs.
    public var end: Date?
    public func duration(at now: Date) -> TimeInterval {
      max(0, (end ?? now).timeIntervalSince(start))
    }
  }
  public var spans: [Span] = []
  public var start: Date?
  /// When the job ended; nil while it runs.
  public var end: Date?
  /// Spans left out once the trace held as many as it keeps.
  public var dropped = 0
  public init() {}
  public func duration(at now: Date) -> TimeInterval {
    guard let start else { return 0 }
    return max(0, (end ?? now).timeIntervalSince(start))
  }
  public func children(of parent: Int?) -> [Span] { spans.filter { $0.parent == parent } }
}
