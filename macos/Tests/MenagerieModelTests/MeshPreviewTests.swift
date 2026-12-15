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
  mesh.select(.vpn(.frankfurt), for: "cloud")
  let layout = mesh.layout(in: CGSize(width: 940, height: 300))
  #expect(layout.points.count == 6)
  #expect(layout.height >= 336)
  #expect(mesh.hops.filter { $0.to == .vpn(.frankfurt) }.count == 1)
  #expect(layout.points[.internet(.frankfurt)] == nil)
  #expect(layout.points[.vpn(.frankfurt)]?.x == layout.points[.internet(.budapest)]?.x)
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
      .device("laptop"), .device("server"), .vpn(.frankfurt),
    ])
}

@Test func gatewayIsLockedUntilItsLastClientMoves() throws {
  var mesh = try preview()
  mesh.select(.device("server"), for: "home")
  #expect(mesh.clients(of: "server") == ["cloud", "home"])
  mesh.select(mesh.direct("cloud"), for: "cloud")
  mesh.select(.vpn(.london), for: "server")
  #expect(mesh.routes["server"] == nil)
  mesh.select(mesh.direct("home"), for: "home")
  mesh.select(.vpn(.london), for: "server")
  #expect(mesh.routes["server"] == .vpn(.london))
}

@Test func vpnStillUsesHostWhenAllOtherDevicesAreDirect() throws {
  var mesh = try preview()
  mesh.select(mesh.direct("cloud"), for: "cloud")
  let layout = mesh.layout(in: CGSize(width: 940, height: 500))
  #expect(
    mesh.hops(for: "laptop") == [
      .init(from: .device("laptop"), to: .device("server")),
      .init(from: .device("server"), to: .vpn(.frankfurt)),
    ])
  #expect(mesh.path(for: "server") == [.device("server"), .internet(.budapest)])
  #expect(layout.points[.device("server")]?.x == 470)
  #expect(layout.points[.device("laptop")]?.y == layout.points[.device("server")]?.y)
  #expect(layout.points[.vpn(.frankfurt)]?.y == layout.points[.device("server")]?.y)
  #expect(layout.points.count == 7)
  mesh.select(.vpn(.london), for: "server")
  #expect(mesh.path(for: "server") == [.device("server"), .vpn(.london)])
}

@Test func vpnHostCanSendItsOwnTrafficThroughAnotherExit() throws {
  var mesh = try preview()
  mesh.select(mesh.direct("cloud"), for: "cloud")
  mesh.select(.device("home"), for: "server")
  let layout = mesh.layout(in: CGSize(width: 940, height: 500))
  #expect(mesh.path(for: "server") == [.device("server"), .device("home"), .internet(.budapest)])
  #expect(mesh.path(for: "laptop") == [.device("laptop"), .device("server"), .vpn(.frankfurt)])
  for hop in mesh.hops {
    let start = try #require(layout.points[hop.from])
    let end = try #require(layout.points[hop.to])
    #expect(start.x < end.x)
  }
}
