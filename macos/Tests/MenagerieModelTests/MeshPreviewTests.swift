import Foundation
import MenagerieCore
import Testing

@testable import Menagerie

private func preview() throws -> MeshPreview {
  MeshPreview(
    try Fleet.parse(
      """
      version: 1
      machines:
        laptop: {}
        server: {role: "Media server, exit node"}
        cloud: {}
        home: {}
      """))
}

@Test func changingExitPreservesEveryDeviceAndTheSharedConnection() throws {
  var mesh = try preview()
  let size = CGSize(width: 680, height: 440)
  for exit in ["server", "home"] {
    mesh.select(.device(exit), for: "cloud")
    #expect(mesh.path(for: "cloud")[1] == .device(exit))
    #expect(mesh.path(for: "server")[1] == .internet(.budapest))
    #expect(mesh.path(for: "home")[1] == .internet(.budapest))
    let layout = mesh.layout(in: size)
    #expect(Set(layout.points.keys) == Set(mesh.names.flatMap { mesh.path(for: $0) }))
    #expect(layout.points.values.allSatisfy { (0...layout.height).contains($0.y) })
    for hop in mesh.hops {
      let start = try #require(layout.points[hop.from])
      let end = try #require(layout.points[hop.to])
      #expect(start.x < end.x)
    }
  }
  mesh.select(.internet(.vienna), for: "cloud")
  #expect(mesh.path(for: "cloud")[1] == .internet(.vienna))
  #expect(mesh.clients(of: "home").isEmpty)
}

@Test func sharedVPNIsOneGatewayAndCannotLoop() throws {
  var mesh = try preview()
  mesh.select(.device("cloud"), for: "server")
  #expect(mesh.path(for: "server")[1] == .internet(.budapest))
  mesh.select(.device("cloud"), for: "cloud")
  #expect(mesh.path(for: "cloud")[1] == .device("server"))
  mesh.select(.vpn(.germany), for: "cloud")
  let layout = mesh.layout(in: CGSize(width: 940, height: 300))
  #expect(layout.points.count == 6)
  #expect(layout.height >= 336)
  #expect(mesh.hops.filter { $0.to == .vpn(.germany) }.count == 1)
  #expect(layout.points[.vpn(.germany)]?.x == layout.points[.internet(.budapest)]?.x)
  #expect(mesh.path(for: "cloud")[1] == mesh.path(for: "laptop")[1])
}

@Test func vpnAndDirectTrafficSplitAtTheSameServer() throws {
  let mesh = try preview()
  #expect(
    mesh.path(for: "cloud") == [
      .device("cloud"), .device("server"), .internet(.budapest),
    ])
  #expect(mesh.path(for: "home") == [.device("home"), .internet(.budapest)])
  #expect(
    mesh.path(for: "laptop") == [
      .device("laptop"), .device("server"), .vpn(.germany),
    ])
}

@Test func gatewayIsLockedUntilItsLastClientMoves() throws {
  var mesh = try preview()
  mesh.select(.device("server"), for: "home")
  #expect(mesh.clients(of: "server") == ["cloud", "home"])
  mesh.select(mesh.direct("cloud"), for: "cloud")
  mesh.select(.vpn(.unitedKingdom), for: "server")
  #expect(mesh.routes["server"] == nil)
  mesh.select(mesh.direct("home"), for: "home")
  mesh.select(.vpn(.unitedKingdom), for: "server")
  #expect(mesh.routes["server"] == .vpn(.unitedKingdom))
}

@Test func vpnStillUsesHostWhenAllOtherDevicesAreDirect() throws {
  var mesh = try preview()
  mesh.select(mesh.direct("cloud"), for: "cloud")
  let layout = mesh.layout(in: CGSize(width: 940, height: 500))
  #expect(
    mesh.hops(for: "laptop") == [
      .init(from: .device("laptop"), to: .device("server")),
      .init(from: .device("server"), to: .vpn(.germany)),
    ])
  #expect(mesh.path(for: "server") == [.device("server"), .internet(.budapest)])
  #expect(layout.points[.device("server")]?.x == 470)
  #expect(layout.points[.device("laptop")]?.y == layout.points[.device("server")]?.y)
  #expect(layout.points[.vpn(.germany)]?.y == layout.points[.device("server")]?.y)
  #expect(layout.points.count == 7)
  mesh.select(.vpn(.unitedKingdom), for: "server")
  #expect(mesh.path(for: "server") == [.device("server"), .vpn(.unitedKingdom)])
}

@Test func vpnHostCanSendItsOwnTrafficThroughAnotherExit() throws {
  var mesh = try preview()
  mesh.select(mesh.direct("cloud"), for: "cloud")
  mesh.select(.device("home"), for: "server")
  let layout = mesh.layout(in: CGSize(width: 940, height: 500))
  #expect(mesh.path(for: "server") == [.device("server"), .device("home"), .internet(.budapest)])
  #expect(mesh.path(for: "laptop") == [.device("laptop"), .device("server"), .vpn(.germany)])
  for hop in mesh.hops {
    let start = try #require(layout.points[hop.from])
    let end = try #require(layout.points[hop.to])
    #expect(start.x < end.x)
  }
}

@MainActor @Test func countryChoicesSurviveNavigationAndRoutineFleetReloads() throws {
  let model = Model()
  let fleet = try Fleet.parse(
    "version: 1\nmachines: {mac: {}, gateway: {role: exit node}, cloud: {}}")
  model.fleet = fleet
  model.selected = "mac"
  model.mesh?.select(.vpn(.japan), for: "mac")
  model.focus = .mesh
  model.mesh?.select(.vpn(.canada), for: "cloud")
  model.selected = "cloud"
  model.fleet = fleet
  let mesh = try #require(model.mesh)
  #expect(mesh.path(for: "mac") == [.device("mac"), .device("gateway"), .vpn(.japan)])
  #expect(mesh.path(for: "cloud") == [.device("cloud"), .device("gateway"), .vpn(.canada)])
  let layout = mesh.layout(in: CGSize(width: 940, height: 500))
  #expect(layout.points[.vpn(.japan)] != layout.points[.vpn(.canada)])
  #expect(layout.points[.vpn(.germany)] == nil)
  model.fleet = try Fleet.parse("version: 1\nmachines: {mac: {}}")
  model.mesh?.select(.vpn(.france), for: "mac")
  #expect(model.mesh?.path(for: "mac") == [.device("mac"), .vpn(.france)])
  model.fleet = nil
  #expect(model.mesh == nil)
}

@Test func changingAnActiveExitRequiresTheExactSetOfAffectedClients() throws {
  var mesh = try preview()
  let clients = mesh.clients(of: "server")
  mesh.select(.device("server"), for: "home")
  mesh.select(.vpn(.japan), for: "server", releasing: clients)
  #expect(mesh.routes["server"] == nil)
  #expect(mesh.clients(of: "server") == ["cloud", "home"])
  mesh.select(.vpn(.japan), for: "server", releasing: ["cloud", "home"])
  #expect(mesh.routes["server"] == .vpn(.japan))
  #expect(mesh.routes["home"] == nil)
  #expect(mesh.routes["cloud"] == nil)
  #expect(mesh.routes["laptop"] == .vpn(.germany))
}

@Test func directRouteStaysClearOfTheHostBetweenTwoVPNCountries() throws {
  var mesh = try preview()
  mesh.select(.vpn(.japan), for: "cloud")
  let layout = mesh.layout(in: CGSize(width: 940, height: 500))
  let home = try #require(layout.points[.device("home")])
  let server = try #require(layout.points[.device("server")])
  let budapest = try #require(layout.points[.internet(.budapest)])
  #expect(home.y == budapest.y)
  #expect(home.y > server.y + 100)
}

@Test func cityExitsShareOnlyMatchingRoutesAndTrackRecentCountries() throws {
  var mesh = try preview()
  let tokyo = MeshPreview.Node.vpn(.japan, city: "Tokyo")
  mesh.select(tokyo, for: "laptop")
  mesh.select(.vpn(.japan), for: "cloud")
  #expect(mesh.vpnExits == [tokyo, .vpn(.japan)])
  #expect(mesh.sharing(tokyo, excluding: "laptop").isEmpty)
  #expect(mesh.path(for: "laptop") == [.device("laptop"), .device("server"), tokyo])
  let layout = mesh.layout(in: CGSize(width: 940, height: 500))
  #expect(layout.points[tokyo] != layout.points[.vpn(.japan)])
  mesh.select(tokyo, for: "cloud")
  #expect(mesh.vpnExits == [tokyo])
  #expect(mesh.sharing(tokyo) == ["laptop", "cloud"])
  #expect(mesh.sharing(tokyo, excluding: "laptop") == ["cloud"])
  #expect(mesh.hops.filter { $0.to == tokyo }.count == 1)
  mesh.select(.vpn(.france, city: "Tokyo"), for: "cloud")
  #expect(mesh.routes["cloud"] == tokyo)
  #expect(mesh.recent == [tokyo, .vpn(.germany), .vpn(.unitedStates, city: "Chicago")])
}

@Test func vpnSearchFindsCountriesAndCities() throws {
  let mesh = try preview()
  #expect(mesh.locations(matching: " tok ") == [.vpn(.japan, city: "Tokyo")])
  #expect(mesh.locations(matching: "sao") == [.vpn(.brazil, city: "São Paulo")])
  #expect(mesh.locations(matching: "Japan") == [.vpn(.japan)])
  #expect(mesh.locations(matching: "server").isEmpty)
  #expect(mesh.locations(matching: "").count == MeshPreview.Country.allCases.count)
}

@Test func recentsKeepTheLastCityForEachCountry() throws {
  var mesh = try preview()
  mesh.select(.vpn(.japan, city: "Osaka"), for: "laptop")
  mesh.select(.vpn(.france), for: "cloud")
  mesh.select(.vpn(.japan), for: "laptop")
  #expect(mesh.recent == [.vpn(.japan), .vpn(.france), .vpn(.germany)])
  #expect(mesh.routes["cloud"] == .vpn(.france))
}

@Test func suggestionsKeepOneRowPerCountryAndPreferTheDraftCity() throws {
  let mesh = try preview()
  let current = MeshPreview.Node.vpn(.japan, city: "Osaka")
  let draft = MeshPreview.Node.vpn(.germany, city: "Berlin")
  let rows = mesh.suggestedLocations(current: current, draft: draft)
  #expect(rows.count == MeshPreview.Country.allCases.count)
  #expect(Set(rows.compactMap(\.country)) == Set(MeshPreview.Country.allCases))
  #expect(rows.prefix(2) == [draft, current])
  #expect(mesh.suggestedLocations(current: current, draft: .vpn(.japan))[1] == .vpn(.japan))
}
