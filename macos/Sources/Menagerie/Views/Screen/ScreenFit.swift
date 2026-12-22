import CoreGraphics

/// Where a picture of `size` sits in a view: as large as fits, centred.
struct ScreenFit: Equatable {
  var size: CGSize
  var frame: CGRect
  init?(size: CGSize, in bounds: CGRect) {
    guard size.width > 0, size.height > 0, bounds.width > 0, bounds.height > 0 else { return nil }
    let scale = min(bounds.width / size.width, bounds.height / size.height)
    let fitted = CGSize(width: size.width * scale, height: size.height * scale)
    self.size = size
    frame = CGRect(
      x: bounds.midX - fitted.width / 2, y: bounds.midY - fitted.height / 2,
      width: fitted.width, height: fitted.height)
  }
  /// The picture's pixel at `point`, or the nearest to it.
  func pixel(at point: CGPoint) -> (x: UInt16, y: UInt16) {
    func along(_ value: CGFloat, from: CGFloat, over length: CGFloat, of pixels: CGFloat) -> UInt16
    {
      UInt16(clamping: Int(min(max(0, (value - from) / length * pixels), pixels - 1)))
    }
    return (
      along(point.x, from: frame.minX, over: frame.width, of: size.width),
      along(point.y, from: frame.minY, over: frame.height, of: size.height)
    )
  }
}
