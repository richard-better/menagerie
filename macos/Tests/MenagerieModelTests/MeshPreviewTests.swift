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
    #expect(mesh.links[.device("cloud")] == .device(exit))
    #expect(mesh.links[.device("server")] == .internet(.budapest))
    #expect(mesh.links[.device("home")] == .internet(.budapest))
    let layout = mesh.layout(in: size)
    #expect(Set(layout.points.keys) == Set(mesh.links.keys).union(mesh.links.values))
    #expect(layout.points.values.allSatisfy { (0...layout.height).contains($0.y) })
    for (from, to) in mesh.links {
      let start = try #require(layout.points[from])
      let end = try #require(layout.points[to])
      #expect(start.x < end.x)
    }
    #expect(layout.points[.device("cloud")]?.y == layout.points[.device(exit)]?.y)
  }
  mesh.select(.internet(.vienna), for: "cloud")
  #expect(mesh.links[.device("cloud")] == .internet(.vienna))
  #expect(mesh.clients(of: "home").isEmpty)
}

@Test func sharedVPNIsOneGatewayAndCannotLoop() throws {
  var mesh = try preview()
  mesh.select(.device("cloud"), for: "server")
  #expect(mesh.links[.device("server")] == .internet(.budapest))
  mesh.select(.device("cloud"), for: "cloud")
  #expect(mesh.links[.device("cloud")] == .device("server"))
  mesh.select(.vpn(.frankfurt), for: "cloud")
  let layout = mesh.layout(in: CGSize(width: 940, height: 300))
  #expect(layout.points.count == 6)
  #expect(layout.height >= 400)
  #expect(mesh.links[.vpn(.frankfurt)] == nil)
  #expect(layout.points[.internet(.frankfurt)] == nil)
  #expect(layout.points[.vpn(.frankfurt)]?.x == layout.points[.internet(.budapest)]?.x)
  #expect(mesh.links[.device("cloud")] == mesh.links[.device("laptop")])
}

@Test func traceSeparatesSharedAddressesFromTrafficHopsAndVPNHosting() throws {
  let mesh = try preview()
  #expect(
    mesh.trace(from: .device("cloud")) == [
      .device("cloud"), .device("server"), .internet(.budapest),
    ])
  #expect(mesh.trace(from: .device("home")) == [.device("home"), .internet(.budapest)])
  #expect(
    mesh.trace(from: .device("laptop")) == [
      .device("laptop"), .vpn(.frankfurt),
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
