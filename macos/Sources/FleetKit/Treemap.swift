import CoreGraphics

/// Squarified treemap layout (Bruls, Huizing and van Wijk): rows of tiles laid
/// along the shorter side of what is left, each row grown while that keeps its
/// tiles closer to square.
public enum Treemap {
  /// One rectangle for each of `sizes`, biggest first, with areas in proportion
  /// to them, together filling `rect`. A size of zero or less gets an empty
  /// rectangle.
  public static func layout(_ sizes: [Double], in rect: CGRect) -> [CGRect] {
    var frames = Array(repeating: CGRect.zero, count: sizes.count)
    let total = sizes.reduce(0) { $0 + max($1, 0) }
    guard total > 0, rect.width > 0, rect.height > 0 else { return frames }
    let scale = Double(rect.width * rect.height) / total
    let areas = sizes.map { max($0, 0) * scale }
    var remaining = rect
    var row: [Int] = []
    var index = 0
    while index < areas.count {
      guard areas[index] > 0 else {
        index += 1
        continue
      }
      let side = Double(min(remaining.width, remaining.height))
      if row.isEmpty || worst(row + [index], areas, side) <= worst(row, areas, side) {
        row.append(index)
        index += 1
      } else {
        remaining = place(row, areas, in: remaining, into: &frames)
        row = []
      }
    }
    if !row.isEmpty { _ = place(row, areas, in: remaining, into: &frames) }
    return frames
  }
  /// The largest aspect ratio a row of `row` would give along `side`.
  private static func worst(_ row: [Int], _ areas: [Double], _ side: Double) -> Double {
    let sum = row.reduce(0) { $0 + areas[$1] }
    guard sum > 0, side > 0 else { return .infinity }
    let largest = row.map { areas[$0] }.max() ?? 0
    let smallest = row.map { areas[$0] }.min() ?? 0
    let squared = side * side
    return max(squared * largest / (sum * sum), (sum * sum) / (squared * smallest))
  }
  /// Lays `row` along the shorter side of `rect`, and returns what is left.
  private static func place(
    _ row: [Int], _ areas: [Double], in rect: CGRect, into frames: inout [CGRect]
  ) -> CGRect {
    let sum = row.reduce(0) { $0 + areas[$1] }
    if rect.width >= rect.height {
      // A column at the left edge.
      let width = CGFloat(sum / Double(rect.height))
      var y = rect.minY
      for index in row {
        let height = CGFloat(areas[index] / sum) * rect.height
        frames[index] = CGRect(x: rect.minX, y: y, width: width, height: height)
        y += height
      }
      return CGRect(
        x: rect.minX + width, y: rect.minY, width: max(rect.width - width, 0),
        height: rect.height)
    } else {
      // A row along the top edge.
      let height = CGFloat(sum / Double(rect.width))
      var x = rect.minX
      for index in row {
        let width = CGFloat(areas[index] / sum) * rect.width
        frames[index] = CGRect(x: x, y: rect.minY, width: width, height: height)
        x += width
      }
      return CGRect(
        x: rect.minX, y: rect.minY + height, width: rect.width,
        height: max(rect.height - height, 0))
    }
  }
}
