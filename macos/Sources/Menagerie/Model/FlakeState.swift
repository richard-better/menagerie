import AppKit
import MenagerieCore
import Observation

@MainActor @Observable final class FlakeState {
  private(set) var avatars: [String: NSImage] = [:]
  var owners: Set<String> { Set(lock?.inputs.compactMap(\.owner) ?? []) }

  func loadAvatars() async {
    let wanted = owners
    avatars = avatars.filter { wanted.contains($0.key) }
    await withTaskGroup(of: (String, Data?).self) { group in
      for owner in wanted where avatars[owner] == nil {
        guard let url = URL(string: "https://github.com/\(owner).png?size=72") else { continue }
        group.addTask {
          let data = try? await URLSession.shared.data(from: url).0
          return (owner, data)
        }
      }
      for await (owner, data) in group where !Task.isCancelled {
        if let data { avatars[owner] = NSImage(data: data) }
      }
    }
  }

  var lock: FlakeLock?
  var checks: [String: FlakeCheck] = [:]
  var failures: [String: String] = [:]
  var checking = false
  var error: String?
  var selection = Set<String>()
  var refresh = UUID()
  private var last: Date?
  private var checkout: [String] = []
  private var generation = UUID()

  func load(_ repo: String, branch: String, force: Bool) async {
    let token = UUID()
    generation = token
    let cancel = Cancellation()
    checking = true
    error = nil
    defer { if token == generation { checking = false } }
    do {
      let next = try await Task.detached { try FlakeLock.read(repo) }.value
      guard generation == token, !Task.isCancelled else { return }
      let same = checkout == [repo, branch] && lock?.inputs == next.inputs
      lock = next
      if same, !force, let last, Date().timeIntervalSince(last) < 1800 { return }
      if !same { selection.removeAll() }
      checkout = [repo, branch]
      last = nil
      checks.removeAll()
      failures.removeAll()
      let targets = next.inputs.filter {
        $0.canUpdate && $0.repository != nil && $0.revision != nil
      }
      await withTaskCancellationHandler {
        for start in stride(from: 0, to: targets.count, by: 4) {
          guard generation == token, !Task.isCancelled else { return }
          await withTaskGroup(of: (String, Result<FlakeCheck, Error>).self) { group in
            for input in targets.dropFirst(start).prefix(4) {
              group.addTask {
                do {
                  return (input.id, .success(try await FlakeCheck.check(input, cancel: cancel)))
                } catch { return (input.id, .failure(error)) }
              }
            }
            for await (name, result) in group where generation == token && !Task.isCancelled {
              switch result {
              case .success(let check): checks[name] = check
              case .failure(let issue): failures[name] = String(describing: issue)
              }
            }
          }
        }
      } onCancel: {
        cancel.cancel()
      }
      if generation == token && !Task.isCancelled { last = Date() }
    } catch {
      guard generation == token else { return }
      lock = nil
      self.error = String(describing: error)
    }
  }
}
