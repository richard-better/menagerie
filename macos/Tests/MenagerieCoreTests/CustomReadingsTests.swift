import Foundation
import Testing

@testable import FleetKit

private func readings(_ json: String) throws -> CustomReadings {
  try CustomReadings.decode(Data("{\"version\": 1, \"readings\": [\(json)]}".utf8))
}

@Test func aReadingShowsItsRowsAndWhatNeedsAttention() throws {
  let lines = try readings(
    """
    {"id": "a", "age_ms": 1000, "max_age_s": 60, "problem": null, "rows": [
      {"label": "Backup", "value": "412 GB", "state": "ok"},
      {"label": "Certificate", "value": "4 days left", "state": "attention"}]}
    """
  ).lines
  #expect(lines.map(\.label) == ["Backup", "Certificate"])
  #expect(lines.map(\.needsAttention) == [false, true])
  #expect(lines.allSatisfy { $0.detail == nil })
}

@Test func aReadingThatStoppedNeedsAttentionWhateverItSays() throws {
  let lines = try readings(
    """
    {"id": "a", "age_ms": 172800000, "max_age_s": 3600, "problem": null,
     "rows": [{"label": "Backup", "value": "412 GB", "state": "ok"}]}
    """
  ).lines
  #expect(lines.first?.needsAttention == true)
  #expect(lines.first?.value.hasPrefix("412 GB · 2") == true)
}

@Test func anUnusableFileIsShownWithItsReason() throws {
  let lines = try readings(
    #"{"id": "broken", "age_ms": 0, "max_age_s": 0, "rows": [], "problem": "invalid JSON"}"#
  ).lines
  #expect(lines.map(\.label) == ["broken"])
  #expect(lines.first?.detail == "invalid JSON")
}

@Test func anotherMachinesTextIsBounded() throws {
  let long = String(repeating: "x", count: 500)
  let row = "{\"label\": \"a\\nb\", \"value\": \"\(long)\", \"state\": \"later\"}"
  let rows = Array(repeating: row, count: 20).joined(separator: ",")
  let lines = try readings(
    "{\"id\": \"a\", \"age_ms\": 0, \"max_age_s\": 1, \"problem\": null, \"rows\": [\(rows)]}"
  ).lines
  #expect(lines.count == 8)
  #expect(lines[0].label == "a b" && lines[0].value.count == 80 && lines[0].needsAttention)
}

@Test func aNewerAnswerIsNotGuessedAt() {
  #expect(throws: FleetError.self) {
    try CustomReadings.decode(Data(#"{"version": 2, "readings": []}"#.utf8))
  }
}

@Test func readingsGoWithTheReportTheyCameWith() throws {
  let some = try readings(
    #"{"id": "a", "age_ms": 0, "max_age_s": 1, "problem": "x", "rows": []}"#)
  #expect(LiveReport(readings: some).readingLines().isEmpty)
}

@Test func anAgentThatSaysLessOrMoreOfItsPluginsIsStillRead() throws {
  let answer = try CustomReadings.decode(
    Data(
      """
      {"version": 1, "plugins": [{"id": "backup", "on": true, "every_s": 60, "sings": true}],
       "readings": [{"id": "backup", "age_ms": 0, "max_age_s": 60, "problem": null,
         "rows": [{"label": "Backup", "value": "412 GB", "state": "ok"}]}]}
      """.utf8))
  #expect(answer.lines.count == 1)
  #expect(answer.plugins?.first?.on == true && answer.plugins?.first?.chooses == false)
}

@Test func rowsKeptFromBeforeAFailureSayWhyOnce() throws {
  let answer = try CustomReadings.decode(
    Data(
      """
      {"version": 1,
       "plugins": [{"id": "backup", "on": true, "problem": "could not reach the bucket"}],
       "readings": [{"id": "backup", "age_ms": 172800000, "max_age_s": 60, "problem": null,
         "rows": [{"label": "Size", "value": "412 GB", "state": "ok"},
                  {"label": "Files", "value": "9", "state": "ok"}]}]}
      """.utf8))
  #expect(answer.lines.map(\.detail) == ["could not reach the bucket", nil])
}
