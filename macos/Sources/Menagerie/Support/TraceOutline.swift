import FleetKit
import Foundation

/// A trace as its view shows it: the spans as rows, each under its parent and
/// in the order they started, and the time spent on each kind of work.
enum TraceOutline {
  struct Row: Identifiable, Equatable {
    var span: Trace.Span
    var depth: Int
    var hasChildren: Bool
    var id: Int { span.id }
  }
  /// The rows, leaving out what is under a span that is not `expanded`.
  static func rows(_ trace: Trace, expanded: (Trace.Span) -> Bool) -> [Row] {
    var children: [Int?: [Trace.Span]] = [:]
    for span in trace.spans { children[span.parent, default: []].append(span) }
    var rows: [Row] = []
    func visit(_ parent: Int?, depth: Int) {
      for span in (children[parent] ?? []).sorted(by: { $0.start < $1.start }) {
        let inside = children[span.id] ?? []
        rows.append(Row(span: span, depth: depth, hasChildren: !inside.isEmpty))
        if !inside.isEmpty && expanded(span) { visit(span.id, depth: depth + 1) }
      }
    }
    visit(nil, depth: 0)
    return rows
  }
  /// Steps, sections and the build open at first; the rest, which can hold
  /// hundreds of downloads or a build's phases, start closed.
  static func opensAtFirst(_ span: Trace.Span) -> Bool {
    [.step, .section, .realisation].contains(span.kind)
  }

  /// Work, not a step or section that only holds it, taking a fifth or more
  /// of a job long enough for that to matter: where to look.
  static func isHot(_ row: Row, total: TimeInterval, now: Date) -> Bool {
    let holds = row.hasChildren && [.step, .section, .realisation].contains(row.span.kind)
    return !holds && row.span.kind != .phase && total >= 10
      && row.span.duration(at: now) >= total * 0.2
  }

  enum Part: String, CaseIterable {
    case evaluate = "Evaluate"
    case caches = "Check caches"
    case build = "Build"
    case activate = "Activate"
    case other = "Other"
  }
  /// The sections of the activation: those that come after Nix has evaluated
  /// or built, and hold no Nix work of their own.
  static func activation(_ trace: Trace) -> Set<Int> {
    let spans = trace.spans
    let nix: Set<Trace.Span.Kind> = [.evaluation, .cacheQueries, .realisation]
    func under(_ span: Trace.Span, _ kind: Trace.Span.Kind) -> Bool {
      var parent = span.parent
      while let next = parent {
        if spans[next].kind == kind { return true }
        parent = spans[next].parent
      }
      return false
    }
    var holdsNix: Set<Int> = []
    for span in spans where nix.contains(span.kind) {
      var parent = span.parent
      while let next = parent {
        holdsNix.insert(next)
        parent = spans[next].parent
      }
    }
    guard
      let nixDone = spans.filter({ nix.contains($0.kind) && !under($0, .realisation) })
        .compactMap(\.end).min()
    else { return [] }
    return Set(
      spans.filter { $0.kind == .section && !holdsNix.contains($0.id) && $0.start >= nixDone }
        .map(\.id))
  }
  /// The time each kind of work took, in order, leaving out what took none.
  /// Work that is neither Nix's nor the activation's, such as pushing and
  /// pulling, is other work.
  static func summary(_ trace: Trace, now: Date) -> [(part: Part, seconds: TimeInterval)] {
    let spans = trace.spans
    let activation = activation(trace)
    func under(_ span: Trace.Span, _ kind: Trace.Span.Kind) -> Bool {
      var parent = span.parent
      while let next = parent {
        if spans[next].kind == kind { return true }
        parent = spans[next].parent
      }
      return false
    }
    var seconds: [Part: TimeInterval] = [:]
    for span in spans {
      let part: Part? =
        switch span.kind {
        case .evaluation where !under(span, .realisation): .evaluate
        case .cacheQueries where !under(span, .realisation): .caches
        case .realisation: .build
        case .section where activation.contains(span.id): .activate
        default: nil
        }
      if let part { seconds[part, default: 0] += span.duration(at: now) }
    }
    seconds[.other] = max(0, trace.duration(at: now) - seconds.values.reduce(0, +))
    return Part.allCases.compactMap { part in
      guard let value = seconds[part], value >= 0.5 else { return nil }
      return (part, value)
    }
  }
}
