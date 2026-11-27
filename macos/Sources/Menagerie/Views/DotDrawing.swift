import AppKit
import SwiftUI

struct DotDrawing: NSViewRepresentable {
  enum Content: Equatable {
    case meter(Double, Color)
    /// Load history scaled so the top row is `ceiling`, such as the CPU count.
    case history(LoadHistory, ceiling: Double)
  }
  let content: Content
  /// A chart column to draw in the accent colour, such as the one under the pointer.
  var highlighted: Int?
  /// The distance between dot centres.
  static let pitch: CGFloat = 6
  func makeNSView(context: Context) -> DrawingView { DrawingView() }
  func updateNSView(_ view: DrawingView, context: Context) {
    guard view.content != content || view.highlighted != highlighted else { return }
    view.content = content
    view.highlighted = highlighted
    view.needsDisplay = true
  }
  final class DrawingView: NSView {
    var content: Content?
    var highlighted: Int?
    override var isFlipped: Bool { true }
    override init(frame: NSRect) {
      super.init(frame: frame)
      setContentHuggingPriority(.defaultLow, for: .horizontal)
      setContentHuggingPriority(.defaultLow, for: .vertical)
    }
    override func viewDidChangeEffectiveAppearance() {
      super.viewDidChangeEffectiveAppearance()
      needsDisplay = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func draw(_ dirtyRect: NSRect) {
      guard let context = NSGraphicsContext.current?.cgContext, let content else { return }
      context.clear(dirtyRect)
      switch content {
      case .meter(let fraction, let color):
        let count = max(1, Int(bounds.width / 6))
        let active = NSColor(color).cgColor
        let inactive = NSColor(Palette.track).cgColor
        for column in 0..<count {
          context.setFillColor(Double(column) / Double(count) < fraction ? active : inactive)
          for row in 0..<2 {
            context.addPath(
              CGPath(
                roundedRect: CGRect(x: column * 6, y: row * 6 + 2, width: 3, height: 3),
                cornerWidth: 0.6, cornerHeight: 0.6, transform: nil))
            context.fillPath()
          }
        }
      case .history(let history, let ceiling):
        let columns = max(1, Int(bounds.width / DotDrawing.pitch))
        let values = history.columns(columns)
        let scale = max(ceiling, values.values.max() ?? 0, 0.01)
        for column in 0..<columns {
          let sample = values[column]
          context.setFillColor(NSColor(Palette.ink.opacity(sample == nil ? 0.15 : 0.65)).cgColor)
          let rows = sample.map { max(1, min(12, Int(($0 / scale * 12).rounded()))) } ?? 1
          if column == highlighted {
            context.setFillColor(NSColor(Palette.accent).cgColor)
          }
          for row in 0..<rows {
            context.fillEllipse(
              in: CGRect(x: column * 6, y: Int(bounds.height) - row * 6 - 4, width: 3, height: 3))
          }
        }
      }
    }
  }
}
