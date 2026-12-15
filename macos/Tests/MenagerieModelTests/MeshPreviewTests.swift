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
    for (from, to) in mesh.links {
      let start = try #require(layout.points[from])
      let end = try #require(layout.points[to])
      #expect(start.x < end.x)
    }
    #expect(layout.points[.device("cloud")]?.y == layout.points[.device(exit)]?.y)
  }
  mesh.select(.internet(.vienna), for: "cloud")
  #expect(mesh.links[.device("cloud")] == .internet(.vienna))
  #expect(!mesh.serving("home"))
}

@Test func sharedVPNIsOneGatewayAndCannotLoop() throws {
  var mesh = try preview()
  mesh.select(.device("cloud"), for: "server")
  #expect(mesh.links[.device("server")] == .internet(.budapest))
  mesh.select(.device("cloud"), for: "cloud")
  #expect(mesh.links[.device("cloud")] == .device("server"))
  mesh.select(.vpn(.frankfurt), for: "cloud")
  let layout = mesh.layout(in: CGSize(width: 940, height: 300))
  #expect(layout.points.count == 7)
  #expect(layout.height >= 400)
  #expect(mesh.links[.vpn(.frankfurt)] == .internet(.frankfurt))
  #expect(mesh.links[.device("cloud")] == mesh.links[.device("laptop")])
}
