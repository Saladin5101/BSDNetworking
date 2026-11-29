/**
  * BSDNetworking - A Network Framework of Swift
  * Copyright (C) 2026  Saladin5101

  * This program is free software: you can redistribute it and/or modify
  * it under the terms of the GNU Affero General Public License as published by
  * the Free Software Foundation, either version 3 of the License, or
  * (at your option) any later version.

  * This program is distributed in the hope that it will be useful,
  * but WITHOUT ANY WARRANTY; without even the implied warranty of
  * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
  * GNU Affero General Public License for more details.

  * You should have received a copy of the GNU Affero General Public License
  * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 **/

import XCTest
@testable import BSDNetworking
import Darwin

final class BSDNetworkingTests: XCTestCase {

    // MARK: - 1. Basic Address Parsing
    func testIPv4AddressParsing() throws {
        guard let addr = SocketAddress(ipv4String: "192.168.1.100", port: 8080) else {
            XCTFail("Failed to parse IPv4 string")
            return
        }
        
        XCTAssertEqual(addr.family, AF_INET)
        XCTAssertEqual(addr.port, 8080)
        
        if let ipv4 = addr.ipv4 {
            let inAddr = ipv4.address
            let ipStr = String(cString: inet_ntoa(inAddr))
            XCTAssertEqual(ipStr, "192.168.1.100")
        } else {
            XCTFail("Failed to extract IPv4 address")
        }
    }

    // MARK: - 2. CMSG Memory Alignment
    func testCMSGAlignment() {
        let dataSize = MemoryLayout<in_pktinfo>.size
        let space = CMSG_SPACE(dataSize)
        let len = CMSG_LEN(dataSize)
        
        XCTAssertTrue(space > len, "SPACE must include padding for alignment")
        // On 64-bit systems, alignment boundary is typically 8 bytes
        XCTAssertEqual(space % MemoryLayout<Int>.size, 0, "Total control space must be aligned to Int size")
    }

    // MARK: - 3. UDP Loopback
    func testUDPLoopback() throws {
        // 1. Server: bind to 127.0.0.1, port 0 (system assigned)
        let server = try Socket(domain: AF_INET, type: SOCK_DGRAM)
        guard let serverAddr = SocketAddress(ipv4String: "127.0.0.1", port: 0) else {
            XCTFail("Failed to create server address")
            return
        }
        try server.bind(to: serverAddr)
        
        // Get the actual bound port
        let boundAddr = try server.getLocalAddress()
        
        // 2. Client: create a standard UDP socket
        let client = try Socket(domain: AF_INET, type: SOCK_DGRAM)
        let payload = "Hello iPXE".data(using: .utf8)!
        
        // Send data
        let sentBytes = try client.send(payload, to: boundAddr)
        XCTAssertEqual(sentBytes, payload.count)
        
        // 3. Server: receive data
        let (receivedData, senderAddr) = try server.receive()
        XCTAssertEqual(receivedData, payload)
        XCTAssertEqual(senderAddr.port, try client.getLocalAddress().port)
    }

    // MARK: - 4. Control Message Parsing Mock
    func testControlMessageParsing() {
        // Manually construct a Data containing sockaddr_dl
        // Verify ipv4RecvInterfaceIndex parsing logic
        var sdl = sockaddr_dl()
        sdl.sdl_index = 42 // Pretend this is the interface index for en0
        
        let data = withUnsafeBytes(of: sdl) { Data($0) }
        
        let cmsg = SocketControlMessage(level: IPPROTO_IP, type: IP_RECVIF, data: data)
        
        let index = cmsg.ipv4RecvInterfaceIndex
        XCTAssertEqual(index, 42, "Failed to extract interface index from sockaddr_dl")
    }
}
