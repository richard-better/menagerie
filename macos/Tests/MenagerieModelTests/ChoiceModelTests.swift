import FleetKit
import Foundation
import Testing

@testable import Menagerie
@testable import MenagerieCore

/// A choice as the agent lists it, turned on and set to run on `box`.
private func plugin(on: Bool = true, machine: String = "box") throws -> LocalPlugin {
  try JSONDecoder().decode(
    LocalPlugin.self,
    from: Data(
      """
      {"id": "country", "built_in": false, "on": \(on), "changed": false, "syncs": false,
       "chooses": true, "stays": false, "digest": "d", "scripts": {}, "settings": [], "values": {},
       "machine": "\(machine)",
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
  // Each device's own, and nothing for the machine that makes it so.
  #expect(model.offers(on: "mac").map(\.subject.id) == ["1"])
  #expect(model.offers(on: "box").isEmpty && model.offers(on: "other").isEmpty)
  let choice = try #require(model.choicePlugins.first)
  await model.choose("jp", for: "1", choice)
  #expect(model.choices["country"]?.list?.subjects.first?.option == "jp")
  #expect(model.choices["country"]?.problem == nil)
  await model.choose("jp", for: "2", choice)
  #expect(model.choices["country"]?.problem == "It did not change.")
  #expect(model.choices["country"]?.changing == nil)

  // Not offered, so not asked for.
  let before = asked.text
  await model.choose("fr", for: "1", choice)
  await model.choose("de", for: "3", choice)
  #expect(asked.text == before)

  // Set to another machine, or turned off, since the owner looked.
  model.plugins = [try plugin(machine: "mac")]
  #expect(model.offers(on: "box").isEmpty)
  await model.choose("de", for: "1", choice)
  #expect(!String(asked.text.dropFirst(before.count)).contains("set"))
  let after = asked.text
  model.plugins = [try plugin(on: false)]
  await model.choose("de", for: "1", choice)
  #expect(asked.text == after && model.offers(on: "mac").isEmpty)
}

@MainActor @Test func aChoiceIsAMachinesByItsAddressBeforeItsName() async throws {
  let model = Model()
  model.fleet = try Fleet.parse(
    "version: 1\nmachines: {box: {ssh: me@box}, lab: {tailscale: '123'}, twin: {}}")
  model.inventory = try Tailnet(
    data: Data(
      """
      {"BackendState":"Running","Peer":{"a":{"ID":"123","HostName":"lab","OS":"linux",
        "Online":true,"TailscaleIPs":["100.70.0.1"]}}}
      """.utf8))
  model.plugins = [try plugin()]
  model.makeChoiceRunner = { _, _ in
    ChoiceRunner { _ in
      CommandResult(
        status: 0,
        output: """
          menagerie-choice
          {"version": 1, "options": [], "subjects": [
            {"id": "100.70.0.9", "label": "lab"}, {"id": "100.70.0.1", "label": "renamed"},
            {"id": "1", "label": "twin"}, {"id": "2", "label": "Twin"}]}
          """)
    }
  }
  await model.readChoices()
  #expect(model.offers(on: "lab").map(\.subject.id) == ["100.70.0.1"])
  #expect(model.offers(on: "twin").isEmpty)
}
