import MenagerieCore
import SwiftUI

/// Load over the last hour or day as columns of dots. Full height is the CPU
/// count, so a busy machine looks busy and an overloaded one turns amber;
/// hovering reads out a column.
struct LoadChart: View {
  var history: LoadHistory
  var cpus: Int
  var height: CGFloat = 72
  @State private var width: CGFloat = 0
  @State private var hovered: Int?
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(readout).font(.callout).monospacedDigit().foregroundStyle(Palette.muted)
        .contentTransition(.numericText())
      DotDrawing(content: .history(history, ceiling: Double(cpus)), highlighted: hovered)
        .frame(maxWidth: .infinity).frame(height: height)
        .onGeometryChange(for: CGFloat.self) {
          $0.size.width
        } action: {
          width = $0
        }
        .onContinuousHover { phase in
          switch phase {
          case .active(let point): hovered = column(at: point.x)
          case .ended: hovered = nil
          }
        }
        .accessibilityElement()
        .accessibilityLabel("Load history")
        .accessibilityValue(summary)
      HStack {
        ForEach(loadAxisLabels(hours: history.hours).enumerated(), id: \.offset) { index, label in
          if index > 0 { Spacer() }
          Text(label)
        }
      }
      .font(.caption).monospacedDigit().foregroundStyle(Palette.muted)
      .accessibilityHidden(true)
    }
  }
  private var columns: Int { max(1, Int(width / DotDrawing.pitch)) }
  private func column(at x: CGFloat) -> Int {
    min(columns - 1, max(0, Int(x / DotDrawing.pitch)))
  }
  private var summary: String {
    "Peak \(history.peak.formatted(.number.precision(.fractionLength(2)))) over the last \(history.hours == 1 ? "hour" : "\(history.hours) hours"), out of \(cpus) CPUs"
  }
  private var readout: String {
    guard let hovered else {
      return "Peak \(history.peak.formatted(.number.precision(.fractionLength(2))))"
    }
    let age = Duration.milliseconds(history.age(ofColumn: hovered, of: columns))
    let when =
      age < .seconds(60)
      ? "now" : "\(age.formatted(.units(allowed: [.hours, .minutes], width: .narrow))) ago"
    guard let value = history.columns(columns)[hovered] else { return "No sample \(when)" }
    return "\(value.formatted(.number.precision(.fractionLength(2)))) \(when)"
  }
}
