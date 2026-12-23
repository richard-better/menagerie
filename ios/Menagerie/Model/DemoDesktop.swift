import UIKit

/// The made-up desktop behind the demo's Screen: a clock that runs and a
/// terminal window to type in and drag about. It is drawn into memory in the
/// byte order the screen library asks for, blue first.
@MainActor final class DemoDesktop {
  static let width = 1280
  static let height = 800
  private static let bounds = CGRect(x: 0, y: 0, width: width, height: height)
  private static let clock = CGRect(x: 1080, y: 0, width: 200, height: 32)
  private static let titleHeight: CGFloat = 32
  private static let lineHeight: CGFloat = 24
  private static let font = UIFont.monospacedSystemFont(ofSize: 17, weight: .regular)

  private let machine: String
  private let context: CGContext
  /// What has changed since it was last drawn, and what since it was last sent.
  private(set) var changed = DemoDesktop.bounds
  private var window = CGRect(x: 200, y: 130, width: 820, height: 500)
  /// Where in the window's title bar a drag took hold.
  private var grip: CGSize?
  private var lines = ["This is a made-up screen. Type help and press Return."]
  private var input = ""

  init?(machine: String) {
    guard
      let context = CGContext(
        data: nil, width: Self.width, height: Self.height, bitsPerComponent: 8,
        bytesPerRow: Self.width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
          | CGBitmapInfo.byteOrder32Little.rawValue)
    else { return nil }
    self.machine = machine
    self.context = context
    // UIKit's drawing starts at the top left.
    context.translateBy(x: 0, y: CGFloat(Self.height))
    context.scaleBy(x: 1, y: -1)
  }

  // MARK: Input

  func pointer(at point: CGPoint, pressed: Bool) {
    guard pressed else {
      grip = nil
      return
    }
    if let grip {
      move(to: CGPoint(x: point.x - grip.width, y: point.y - grip.height))
    } else if title.contains(point) {
      grip = CGSize(width: point.x - window.minX, height: point.y - window.minY)
    }
  }
  private func move(to origin: CGPoint) {
    let old = window
    window.origin = CGPoint(
      x: min(max(origin.x, 0), Self.bounds.width - window.width),
      y: min(max(origin.y, 32), Self.bounds.height - window.height))
    if window != old { change(old.union(window)) }
  }
  /// A key going down, by its X11 name, as VNC sends it.
  func press(key: UInt32) {
    switch key {
    case 0xff0d, 0xff8d: enter()
    case 0xff08: if !input.isEmpty { input.removeLast() }
    case 0x20...0x7e, 0xa0...0xff: type(String(UnicodeScalar(key)!))
    // Any other character is its Unicode number with a flag on it.
    case 0x0100_0100...0x0110_ffff:
      guard let scalar = UnicodeScalar(key - 0x0100_0000) else { return }
      type(String(scalar))
    default: return
    }
    change(window)
  }
  /// Text from the phone's clipboard goes where typing does.
  func paste(_ text: String) {
    type(text.replacing("\r", with: "").replacing("\n", with: " "))
    change(window)
  }
  private func type(_ text: String) { input = String((input + text).prefix(60)) }
  private func enter() {
    let command = input.trimmingCharacters(in: .whitespaces)
    lines.append(prompt + input)
    input = ""
    switch command {
    case "": break
    case "help":
      lines.append("Try: hostname, uptime, ls, date, clear. Hold the title to drag the window.")
    case "hostname": lines.append(machine)
    case "uptime": lines.append("up 3 days, 4:48, 1 user, load averages: 0.61 0.72 0.80")
    case "ls": lines.append("Desktop  Documents  Downloads  src")
    case "date": lines.append(Date.now.formatted(date: .complete, time: .standard))
    case "clear": lines = []
    default: lines.append("\(command): not in the demo. Type help for what is.")
    }
    lines = lines.suffix(Int((window.height - Self.titleHeight - 24) / Self.lineHeight) - 1)
  }
  func tick() { change(Self.clock) }
  func changeAll() { changed = Self.bounds }
  private func change(_ rect: CGRect) {
    // A window's shadow reaches past it.
    changed = changed.union(rect.insetBy(dx: -24, dy: -24)).intersection(Self.bounds).integral
  }

  // MARK: Drawing

  private var title: CGRect {
    CGRect(x: window.minX, y: window.minY, width: window.width, height: Self.titleHeight)
  }
  private var prompt: String { "me@\(machine) ~ $ " }

  /// Draws what changed, and gives its pixels row by row.
  func draw() -> (rect: CGRect, pixels: Data)? {
    let rect = changed
    guard !rect.isEmpty else { return nil }
    changed = .null
    UIGraphicsPushContext(context)
    context.saveGState()
    context.clip(to: rect)
    drawScene()
    context.restoreGState()
    UIGraphicsPopContext()
    guard let data = context.data else { return nil }
    let row = Int(rect.width) * 4
    var pixels = Data(capacity: row * Int(rect.height))
    for y in Int(rect.minY)..<Int(rect.maxY) {
      let start = data + y * context.bytesPerRow + Int(rect.minX) * 4
      pixels.append(start.assumingMemoryBound(to: UInt8.self), count: row)
    }
    return (rect, pixels)
  }
  private func drawScene() {
    fill(Self.bounds, UIColor(red: 0.24, green: 0.33, blue: 0.29, alpha: 1))
    fill(CGRect(x: 0, y: 0, width: Self.width, height: 32), UIColor(white: 0.08, alpha: 1))
    write(machine, at: CGPoint(x: 16, y: 5), .white)
    write(
      Date.now.formatted(date: .omitted, time: .standard), at: CGPoint(x: 1120, y: 5), .white)

    context.saveGState()
    context.setShadow(offset: .zero, blur: 20, color: UIColor.black.withAlphaComponent(0.5).cgColor)
    fill(window, UIColor(white: 0.1, alpha: 1))
    context.restoreGState()
    fill(title, UIColor(white: 0.22, alpha: 1))
    write("Terminal", at: CGPoint(x: title.minX + 14, y: title.minY + 5), .white)
    var y = title.maxY + 12
    for line in lines + [prompt + input + "▏"] {
      write(line, at: CGPoint(x: window.minX + 14, y: y), UIColor(white: 0.88, alpha: 1))
      y += Self.lineHeight
    }
  }
  private func fill(_ rect: CGRect, _ color: UIColor) {
    context.setFillColor(color.cgColor)
    context.fill(rect)
  }
  private func write(_ text: String, at point: CGPoint, _ color: UIColor) {
    (text as NSString).draw(at: point, withAttributes: [.font: Self.font, .foregroundColor: color])
  }
}
