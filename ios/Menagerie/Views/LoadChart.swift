import FleetKit
import SwiftUI

/// Load as columns of dots, the Mac app's chart. Full height is the CPU count,
/// so an overloaded machine turns amber; touching the chart reads out a column.
struct LoadChart: View {
  var history: LoadHistory
  var cpus: Int
  var height: CGFloat = 108
  /// The distance between dot centres.
  static let pitch: CGFloat = 6
  @State private var width: CGFloat = 0
  @State private var touched: Int?
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(readout).font(.callout).monospacedDigit().foregroundStyle(Palette.muted)
      Canvas { context, size in
        let columns = max(1, Int(size.width / Self.pitch))
        let rows = max(1, Int(size.height / Self.pitch))
        let values = history.columns(columns)
        let ceiling = max(Double(cpus), 0.01)
        for column in 0..<columns {
          let sample = values[column]
          let lit = sample.map { max(1, min(rows, Int(($0 / ceiling * Double(rows)).rounded()))) }
          let color =
            column == touched
            ? Palette.accent
            : (sample ?? 0) > ceiling
              ? Palette.amber : Palette.ink.opacity(sample == nil ? 0.25 : 0.7)
          for row in 0..<rows {
            let dot = CGRect(
              x: CGFloat(column) * Self.pitch, y: size.height - CGFloat(row) * Self.pitch - 4,
              width: 3, height: 3)
            context.fill(
              Path(ellipseIn: dot), with: .color(row < (lit ?? 0) ? color : Palette.track))
          }
        }
      }
      .frame(height: height)
      .onGeometryChange(for: CGFloat.self) {
        $0.size.width
      } action: {
        width = $0
      }
      .simultaneousGesture(
        DragGesture(minimumDistance: 0)
          .onChanged { touched = column(at: $0.location.x) }
          .onEnded { _ in touched = nil }
      )
      .sensoryFeedback(.selection, trigger: touched) { _, new in new != nil }
      .accessibilityElement()
      .accessibilityLabel("Load history")
      .accessibilityValue(
        "Peak \(history.peak.formatted(.number.precision(.fractionLength(2)))) out of \(cpus) CPUs")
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
  private var columns: Int { max(1, Int(width / Self.pitch)) }
  private func column(at x: CGFloat) -> Int { min(columns - 1, max(0, Int(x / Self.pitch))) }
  private var readout: String {
    guard let touched else {
      return "Peak \(history.peak.formatted(.number.precision(.fractionLength(2))))"
    }
    let age = Duration.milliseconds(history.age(ofColumn: touched, of: columns))
    let when =
      age < .seconds(60)
      ? "now" : "\(age.formatted(.units(allowed: [.hours, .minutes], width: .narrow))) ago"
    guard let value = history.columns(columns)[touched] else { return "No sample \(when)" }
    return "\(value.formatted(.number.precision(.fractionLength(2)))) \(when)"
  }
}
