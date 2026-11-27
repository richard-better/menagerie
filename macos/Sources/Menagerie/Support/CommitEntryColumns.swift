extension CommitEntry {
  /// How many graph columns this row uses: its dot and every line outlet.
  var columns: UInt {
    lines.reduce(dotOffset ?? 0) { max($0, $1.parentIndex ?? 0, $1.childIndex ?? 0) } + 1
  }
}
