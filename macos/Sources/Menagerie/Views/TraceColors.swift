import MenagerieCore
import SwiftUI

/// Each kind of work keeps one colour in the trace, its bars and its summary
/// alike, from the graph's line colours; steps and sections, which only hold
/// work, stay muted.
extension Trace.Span.Kind {
  var color: Color {
    switch self {
    case .step, .section: Palette.muted.opacity(0.45)
    case .evaluation: Palette.graphLines[1]
    case .fetch: Palette.graphLines[1].opacity(0.6)
    case .cacheQueries: Palette.graphLines[2]
    case .realisation: Palette.graphLines[3].opacity(0.55)
    case .build: Palette.graphLines[3]
    case .phase: Palette.graphLines[3].opacity(0.6)
    case .downloads: Palette.graphLines[5].opacity(0.55)
    case .download: Palette.graphLines[5]
    }
  }
}
extension TraceOutline.Part {
  var color: Color {
    switch self {
    case .evaluate: Trace.Span.Kind.evaluation.color
    case .caches: Trace.Span.Kind.cacheQueries.color
    case .build: Trace.Span.Kind.build.color
    case .activate: Palette.graphLines[4]
    case .other: Palette.muted.opacity(0.45)
    }
  }
}
