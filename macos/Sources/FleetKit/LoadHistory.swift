/// Load samples bucketed into chart columns: each column keeps the highest load
/// in its slice of the window, oldest on the left. Samples outside the window,
/// or with timestamps that overflow, are dropped.
public struct LoadHistory: Equatable, Sendable {
  public struct Sample: Equatable, Sendable {
    public var at: Int64
    public var value: Double
    public init(at: Int64, value: Double) {
      self.at = at
      self.value = value
    }
  }
  public var samples: [Sample]
  /// The agent's clock when it reported, in milliseconds.
  public var now: Int64
  public var hours: Int
  public init(samples: [Sample], now: Int64, hours: Int) {
    self.samples = samples
    self.now = now
    self.hours = hours
  }
  public var interval: Int64 { Int64(hours) * 3_600_000 }
  public func columns(_ count: Int) -> [Int: Double] {
    let count = max(1, count)
    var values: [Int: Double] = [:]
    for sample in samples {
      guard let age = age(of: sample) else { continue }
      let column = Int((1 - Double(age) / Double(interval)) * Double(count - 1))
      values[column] = max(values[column] ?? 0, sample.value)
    }
    return values
  }
  public var peak: Double { samples.filter { age(of: $0) != nil }.map(\.value).max() ?? 0 }
  private func age(of sample: Sample) -> Int64? {
    let age = now.subtractingReportingOverflow(sample.at)
    guard !age.overflow, (0...interval).contains(age.partialValue) else { return nil }
    return age.partialValue
  }
  /// How long before `now` a column starts, in milliseconds.
  public func age(ofColumn column: Int, of count: Int) -> Int64 {
    guard count > 1 else { return 0 }
    return Int64((1 - Double(column) / Double(count - 1)) * Double(interval))
  }
}
