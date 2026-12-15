import Foundation

public struct FlakeCheck: Sendable {
  public let head: String
  public let ahead: Int?
  public let diverged: Bool

  public static func check(_ input: FlakeLock.Input, cancel: Cancellation) async throws -> Self {
    guard let repo = input.repository, let revision = input.revision,
      FlakeLock.Input.isSHA(revision)
    else { throw FleetError("No GitHub revision") }
    let ref = input.ref ?? "HEAD"
    guard ref.wholeMatch(of: /[a-zA-Z0-9._\/+-]+/) != nil, !ref.contains("..") else {
      throw FleetError("Unsupported Git ref")
    }
    struct Revision: Decodable { let sha: String }
    let data = try await request("repos/\(repo)/commits/\(ref)", filter: "{sha}", cancel: cancel)
    let head = try JSONDecoder().decode(Revision.self, from: data).sha
    guard FlakeLock.Input.isSHA(head) else { throw FleetError("Invalid GitHub revision") }
    if head == revision { return Self(head: head, ahead: 0, diverged: false) }
    struct Comparison: Decodable {
      let aheadBy: Int
      let behindBy: Int
    }
    do {
      // GitHub includes the file diff on page one. Only the counts are needed.
      let result = try await request(
        "repos/\(repo)/compare/\(revision)...\(head)?per_page=1&page=2",
        filter: "{ahead_by,behind_by}", cancel: cancel)
      let decoder = JSONDecoder()
      decoder.keyDecodingStrategy = .convertFromSnakeCase
      let comparison = try decoder.decode(Comparison.self, from: result)
      return Self(
        head: head, ahead: comparison.aheadBy,
        diverged: comparison.behindBy > 0)
    } catch {
      return Self(head: head, ahead: nil, diverged: false)
    }
  }

  private static func request(_ path: String, filter: String, cancel: Cancellation) async throws
    -> Data
  {
    if let gh = flakeTool("gh") {
      let result = try Runner.run(
        Command(gh, ["api", "--hostname", "github.com", path, "--jq", filter], timeout: 25),
        cancel: cancel)
      if result.status == 0 { return Data(result.output.utf8) }
    }
    try Task.checkCancellation()
    guard let url = URL(string: "https://api.github.com/" + path) else {
      throw FleetError("Invalid GitHub URL")
    }
    let (data, response) = try await URLSession.shared.data(
      for: URLRequest(url: url, timeoutInterval: 20))
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      throw FleetError("GitHub couldn’t check this input. Check access and API limits.")
    }
    return data
  }
}
