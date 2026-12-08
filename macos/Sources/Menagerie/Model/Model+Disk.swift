import MenagerieCore

/// What fills a machine's disk, as its agent scans it.
extension Model {
  /// The selected machine has an agent to scan its disk.
  var canShowDisk: Bool { fleet?.machines[selected]?.agent != nil }
  /// Shows what fills the selected machine's disk, scanning it the first time.
  func showDisk() {
    guard canShowDisk else { return }
    focus = .disk
    followDisk(selected, scan: false)
  }
  /// Scans the selected machine's disk again.
  func scanDisk() {
    guard canShowDisk else { return }
    followDisk(selected, scan: true)
  }
  /// Asks `name`'s agent for its scan, and keeps asking while one runs and the
  /// disk stays in focus. A disk never scanned is scanned.
  func followDisk(
    _ name: String, scan: Bool, every interval: Duration = .seconds(1),
    report: @escaping @Sendable (String) async throws -> DiskReport = {
      try await DiskClient.report(agent: $0)
    },
    start: @escaping @Sendable (String) async throws -> DiskReport = {
      try await DiskClient.scan(agent: $0)
    }
  ) {
    diskFollower?.cancel()
    guard let agent = fleet?.machines[name]?.agent else { return }
    diskFollower = Task { [weak self] in
      var scan = scan
      while !Task.isCancelled {
        do {
          var answer = try await scan ? start(agent) : report(agent)
          if !scan, answer.last == nil, answer.scanning == nil, answer.error == nil {
            answer = try await start(agent)
          }
          scan = false
          guard let self, !Task.isCancelled else { return }
          self.disks[name, default: DiskState()].report = answer
          self.disks[name]?.error = nil
          if answer.scanning == nil { return }
        } catch {
          guard let self, !Task.isCancelled else { return }
          self.disks[name, default: DiskState()].error =
            (error as? FleetError)?.description ?? error.localizedDescription
          // No longer followed, so no longer shown as running: Scan Again
          // picks up the agent's scan if it still runs.
          self.disks[name]?.report?.scanning = nil
          return
        }
        try? await Task.sleep(for: interval)
        guard let self, self.focus == .disk, self.selected == name else { return }
      }
    }
  }
}
