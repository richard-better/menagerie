import Foundation
import Testing

@testable import MenagerieCore

@Test func tailnetInventory() throws {
  let data = Data(
    """
    {"BackendState":"Running","Self":{"HostName":"local"},"Peer":{
      "a":{"ID":"1","Online":false,"HostName":"archive","TailscaleIPs":["100.70.0.1"]},
      "b":{"ID":"2","Online":true,"HostName":"-oBad","DNSName":"studio.example.ts.net.",
        "OS":"macOS","TailscaleIPs":["fd7a:115c:a1e0::2","100.70.0.2"]},
      "c":{"Online":true,"TailscaleIPs":["127.0.0.1","-oBad"]},
      "d":{"HostName":"vault","TailscaleIPs":["fd7a:115c:a1e0::4"]}
    }}
    """.utf8)
  let peers = try Tailnet(data: data).peers
  #expect(peers.map(\.name) == ["studio", "archive", "vault"])
  let first = try #require(peers.first)
  #expect(first.dns == "studio.example.ts.net")
  #expect(first.shell(user: "me")?.arguments == ["-tt", "-l", "me", "--", "100.70.0.2"])
  #expect(first.shell(user: "")?.arguments == ["-tt", "--", "100.70.0.2"])
  #expect(first.shell(user: "-oBad") == nil)
  #expect(peers.last?.shell(user: "me") == nil)
}

@Test func tailnetConnectionState() throws {
  #expect(try Tailnet(data: Data(#"{"BackendState":"Running","Peer":null}"#.utf8)).peers.isEmpty)
  #expect(throws: FleetError.self) {
    try Tailnet(data: Data(#"{"BackendState":"Stopped"}"#.utf8))
  }
}
