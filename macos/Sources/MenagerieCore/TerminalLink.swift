import Foundation

/// A web address on the terminal's screen and the cells it covers, as one
/// range of cell indices for each row it runs across.
public struct TerminalLink: Sendable, Equatable {
  public var url: URL
  public var cells: [ClosedRange<Int>]
  public func contains(_ cell: Int) -> Bool { cells.contains { $0.contains(cell) } }
}
extension TerminalFrame {
  /// The web addresses on screen. Only `http` and `https`: output from another
  /// machine must not be able to open a file or another app's own scheme. An
  /// address that fills its row to the edge carries on into the next row.
  public func links() -> [TerminalLink] {
    // One character for each cell, with a line break where a row ends short.
    var grid = [Character](repeating: " ", count: columns * rows)
    for glyph in glyphs where glyph.row < rows && glyph.column < columns {
      let index = glyph.row * columns + glyph.column
      grid[index] = glyph.text.count == 1 ? glyph.text.first! : "\u{fffc}"
      for extra in 1..<max(1, glyph.width) where glyph.column + extra < columns {
        grid[index + extra] = "\u{fffc}"
      }
    }
    var text = ""
    var cells: [Int] = []
    for row in 0..<rows {
      for column in 0..<columns {
        text.append(grid[row * columns + column])
        cells.append(row * columns + column)
      }
      if grid[row * columns + columns - 1] == " " {
        text.append("\n")
        cells.append(-1)
      }
    }
    return text.matches(of: /https?:\/\/[^\s<>"'`\x{fffc}]+/).compactMap { match in
      var address = match.output
      // Punctuation after an address belongs to the sentence around it, as
      // does a bracket that closes one opened before the address.
      while let last = address.last,
        ".,;:!?".contains(last)
          || (")]}".contains(last)
            && address.count { $0 == last } > address.count { $0 == opening(last) })
      {
        address.removeLast()
      }
      guard let url = URL(string: String(address)), url.host?.isEmpty == false else { return nil }
      let start = text.distance(from: text.startIndex, to: address.startIndex)
      var ranges: [ClosedRange<Int>] = []
      for cell in cells[start..<start + address.count] {
        if let last = ranges.last, last.upperBound + 1 == cell, cell % columns != 0 {
          ranges[ranges.count - 1] = last.lowerBound...cell
        } else {
          ranges.append(cell...cell)
        }
      }
      return TerminalLink(url: url, cells: ranges)
    }
  }
  private func opening(_ closing: Character) -> Character {
    closing == ")" ? "(" : closing == "]" ? "[" : "{"
  }
}
