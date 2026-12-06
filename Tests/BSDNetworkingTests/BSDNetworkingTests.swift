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

    // MARK: - 1. Type Safety Tests (New API)
    
    func testTypeSafeWrappers() {
        // Verify that the strongly-typed enums map to the correct C constants
        XCTAssertEqual(AddressFamily.inet.rawValue, AF_INET)
        XCTAssertEqual(AddressFamily.inet6.rawValue, AF_INET6)
        XCTAssertEqual(AddressFamily.local.rawValue, AF_UNIX)
        XCTAssertEqual(AddressFamily.link.rawValue, AF_LINK)
        
        XCTAssertEqual(SocketType.stream.rawValue, SOCK_STREAM)
        XCTAssertEqual(SocketType.dgram.rawValue, SOCK_DGRAM)
        XCTAssertEqual(SocketType.raw.rawValue, SOCK_RAW)
        
        // Test the raw value initialization catch-all
        let customFamily = AddressFamily(rawValue: 999)
        XCTAssertEqual(customFamily.rawValue, 999)
    }

    // MARK: - 2. Socket Address Tests

    func testIPv4AddressParsing() throws {
        guard let addr = SocketAddress(ipv4String: "192.168.1.100", port: 8080) else {
            XCTFail("Failed to parse IPv4 string")
            return
        }
        
        XCTAssertEqual(addr.family, AF_INET)
        XCTAssertEqual(addr.port, 8080)
        
        if let ipv4 = addr.ipv4 {
            var inAddr = ipv4.address
            let ipStr = String(cString: inet_ntoa(inAddr))
            XCTAssertEqual(ipStr, "192.168.1.100")
        } else {
            XCTFail("Failed to extract IPv4 address")
        }
    }

    func testIPv6AddressParsing() throws {
        guard let addr = SocketAddress(ipv6String: "::1", port: 9090) else {
            XCTFail("Failed to parse IPv6 string")
            return
        }
        
        XCTAssertEqual(addr.family, AF_INET6)
        XCTAssertEqual(addr.port, 9090)
    }

    // MARK: - 3. Ancillary Data Memory Alignment Tests

    func testCMSGAlignment() {
        let dataSize = MemoryLayout<in_pktinfo>.size
        let space = CMSG_SPACE(dataSize)
        let len = CMSG_LEN(dataSize)
        
        XCTAssertTrue(space > len, "SPACE must include padding for alignment")
        XCTAssertEqual(space % MemoryLayout<Int>.size, 0, "Total space must be aligned to Int size")
    }

    func testControlMessageParsing() {
        // Manually construct a Data containing sockaddr_dl
        var sdl = sockaddr_dl()
        sdl.sdl_index = 42
        
        let data = withUnsafeBytes(of: sdl) { Data($0) }
        let cmsg = SocketControlMessage(level: IPPROTO_IP, type: IP_RECVIF, data: data)
        
        let index = cmsg.ipv4RecvInterfaceIndex
        XCTAssertEqual(index, 42, "Failed to extract interface index from sockaddr_dl")
    }

    // MARK: - 4. Real Network Loopback Tests (Crucial for CI)
    
    func testUDPServerAsyncReceive() async throws {
        // Use port 0 to let the system assign a random available port.
        // This is CRITICAL for CI, as binding to port 67 requires root privileges which CI lacks.
        let server = try UDPServer(port: 0)
        defer { server.close() }
        let boundPort = try server.getBoundPort()
        
        // Setup a client socket to send data to the server
        let client = try Socket(domain: .inet, type: .dgram)
        defer { client.close() }
        let serverAddr = SocketAddress(ipv4String: "127.0.0.1", port: boundPort)!
        let testPayload = "Hello BSDNetworking".data(using: .utf8)!
        
        _ = try client.send(testPayload, to: serverAddr)
        
        // Await the receive
        let (payload, senderAddr, _) = try await server.receive()
        
        XCTAssertEqual(payload, testPayload)
        XCTAssertEqual(senderAddr.family, AF_INET)

    }
    
    func testUDPServerCancelsReceiveWithoutClosingSocket() async throws {
        let server = try UDPServer(port: 0)
        defer { server.close() }

        let started = expectation(description: "Receive task started")
        let cancelled = expectation(description: "Receive completed without a datagram")
        let receiver = Task {
            started.fulfill()
            defer { cancelled.fulfill() }
            do {
                _ = try await server.receive()
                XCTFail("Expected cancellation")
            } catch is CancellationError {
                // Expected.
            } catch {
                XCTFail("Expected CancellationError, got \(error)")
            }
        }

        await fulfillment(of: [started], timeout: 2)
        receiver.cancel()
        await fulfillment(of: [cancelled], timeout: 2)
        XCTAssertGreaterThan(try server.getBoundPort(), 0)
    }

    func testUDPServerBroadcastRejectsUnknownInterface() throws {
        let server = try UDPServer(port: 0)
        defer { server.close() }

        let missingIndex = UInt32.max
        XCTAssertThrowsError(try server.sendBroadcast(Data([1]), fromInterfaceIndex: missingIndex)) { error in
            XCTAssertEqual(error as? BSDNetworkError, .interfaceNotFound(index: missingIndex))
        }
    }

    func testUDPServerSyncReceive() throws {
        let server = try UDPServer(port: 0)
        let boundPort = try server.getBoundPort()
        
        let client = try Socket(domain: .inet, type: .dgram)
        let serverAddr = SocketAddress(ipv4String: "127.0.0.1", port: boundPort)!
        let testPayload = "Sync Hello".data(using: .utf8)!
        
        _ = try client.send(testPayload, to: serverAddr)
        
        // Blocking receive
        let (payload, _, _) = try server.receiveSync()
        XCTAssertEqual(payload, testPayload)
        
        server.close()
        client.close()
    }
}
