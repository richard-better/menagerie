import FleetKit
import Foundation
import Testing

@testable import Menagerie
@testable import MenagerieCore

/// A choice as the agent lists it, turned on and set to run on `box`.
private func plugin(on: Bool = true) throws -> LocalPlugin {
  try JSONDecoder().decode(
    LocalPlugin.self,
    from: Data(
      """
      {"id": "country", "built_in": false, "on": \(on), "changed": false, "syncs": false,
       "chooses": true, "stays": false, "digest": "d", "scripts": {}, "settings": [], "values": {},
       "machine": "box",
       "choice": {"title": "Country", "list": ["list"], "set": ["set", "{subject}", "{option}"]}}
      """.utf8))
}

@MainActor @Test func aChoiceShowsWhatIsSoAndNotWhatWasAsked() async throws {
  let model = Model()
  model.fleet = try Fleet.parse("version: 1\nmachines: {box: {ssh: me@box}, mac: {}, other: {}}")
  model.plugins = [try plugin()]
  let asked = OutputBuffer()
  model.makeChoiceRunner = { _, _ in
    ChoiceRunner { input in
      asked.append(input)
      // It says yes to everything and gives the phone nothing.
      let mac = asked.text.contains("set '1' 'jp'") ? "jp" : "de"
      return CommandResult(
        status: 0,
        output: """
          menagerie-choice
          {"version": 1,
           "options": [{"id": "de", "label": "Germany"}, {"id": "jp", "label": "Japan"}],
           "subjects": [{"id": "1", "label": "Mac", "option": "\(mac)"}, {"id": "2", "label": "phone"}]}
          """)
    }
  }
  await model.readChoices()
  #expect(model.offers(on: "box").first?.subjects.map(\.id) == ["1", "2"])
  #expect(model.offers(on: "mac").first?.subjects.map(\.id) == ["1"])
  #expect(model.offers(on: "other").isEmpty)
  let choice = try #require(model.choicePlugins.first)
  await model.choose("jp", for: "1", choice)
  #expect(model.choices["country"]?.list?.subjects.first?.option == "jp")
  #expect(model.choices["country"]?.problem == nil)
  await model.choose("jp", for: "2", choice)
  #expect(model.choices["country"]?.problem == "It did not change.")
  #expect(model.choices["country"]?.changing == nil)

  model.plugins = [try plugin(on: false)]
  let before = asked.text
  await model.choose("de", for: "1", choice)
  #expect(asked.text == before && model.choices["country"] == nil)
}
