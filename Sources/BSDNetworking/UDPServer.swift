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

import Foundation
import Darwin

/// A UDP server that supports receiving broadcast packets with interface metadata
/// via `recvmsg` and `IP_RECVIF`/`IP_PKTINFO`.
public final class UDPServer: @unchecked Sendable {
    private let socket: Socket
    private let port: UInt16
    private let receiveBufferSize: Int
    private let queue = DispatchQueue(label: "com.bsdnetworking.udpserver", qos: .userInitiated)

    public init(port: UInt16, receiveBufferSize: Int = 65535) throws {
        self.port = port
        self.receiveBufferSize = receiveBufferSize

        socket = try Socket(domain: .inet, type: .dgram, protocol: IPPROTO_UDP)

        try socket.enableReuseAddress()
        try socket.enableReusePort()
        try socket.enableBroadcast()
        try socket.enableIPv4RecvIf()
        try socket.enableIPv4PacketInfo()

        // Bind to INADDR_ANY
        let anyAddress = in_addr(s_addr: INADDR_ANY)
        let bindAddr = SocketAddress(ipv4Address: anyAddress, port: port)
        try socket.bind(to: bindAddr)
        
        // Note: For async/await compatibility and to avoid messing up non-blocking semantics,
        // we do not set setNonBlocking(true) here. Instead, blocking calls are offloaded to a DispatchQueue.
    }

    /// Receive a single packet with full ancillary data asynchronously.
    public func receive() async throws -> (Data, SocketAddress, [SocketControlMessage]) {
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    let message = try self.socket.recvmsg(maxSize: self.receiveBufferSize)
                    let addr = message.address ?? SocketAddress(ipv4Address: in_addr(s_addr: 0), port: 0)
                    continuation.resume(returning: (message.payload, addr, message.controlMessages))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Receive a packet synchronously (blocking). Useful inside your own loops.
    public func receiveSync() throws -> (Data, SocketAddress, [SocketControlMessage]) {
        let message = try socket.recvmsg(maxSize: receiveBufferSize)
        let addr = message.address ?? SocketAddress(ipv4Address: in_addr(s_addr: 0), port: 0)
        return (message.payload, addr, message.controlMessages)
    }

    /// Send a reply to a specific address on a specific interface.
    public func sendReply(_ data: Data, to address: SocketAddress, interfaceIndex: UInt32) throws {
        var message = SocketMessage(payload: data, address: address)

        // Construct IP_PKTINFO
        var pktinfo = in_pktinfo()
        pktinfo.ipi_ifindex = interfaceIndex
        
        // Fetch source IP and populate it to prevent EINVAL errors.
        if let ip = try? InterfaceEnumerator.ipv4Address(forInterface: interfaceIndex) {
            pktinfo.ipi_spec_dst = ip
        }

        let pktinfoData = withUnsafeBytes(of: pktinfo) { Data($0) }
        let controlMsg = SocketControlMessage(level: IPPROTO_IP, type: IP_PKTINFO, data: pktinfoData)
        message.controlMessages = [controlMsg]

        _ = try socket.sendmsg(message)
    }

    /// Send a broadcast reply (e.g., DHCP OFFER/ACK to 255.255.255.255:68).
    public func sendBroadcast(_ data: Data, fromInterfaceIndex: UInt32, targetPort: UInt16 = 68) throws {
        let broadcastAddr = in_addr(s_addr: INADDR_BROADCAST)
        
        // Target port is typically 68 (DHCP Client).
        let addr = SocketAddress(ipv4Address: broadcastAddr, port: targetPort)

        var message = SocketMessage(payload: data, address: addr)

        var pktinfo = in_pktinfo()
        pktinfo.ipi_ifindex = fromInterfaceIndex
        
        // CRITICAL: Must populate the local IPv4 address, otherwise macOS will return EINVAL.
        if let ip = try? InterfaceEnumerator.ipv4Address(forInterface: fromInterfaceIndex) {
            pktinfo.ipi_spec_dst = ip
        } else {
            // Fallback: If IP cannot be found (e.g., some virtual interfaces lack IPs),
            // drop control messages and send broadcast directly.
            try socket.send(data, to: addr)
            return
        }

        let pktinfoData = withUnsafeBytes(of: pktinfo) { Data($0) }
        let controlMsg = SocketControlMessage(level: IPPROTO_IP, type: IP_PKTINFO, data: pktinfoData)
        message.controlMessages = [controlMsg]

        _ = try socket.sendmsg(message)
    }

    public func getBoundPort() throws -> UInt16 {
        let localAddr = try socket.getLocalAddress()
        return localAddr.ipv4?.port ?? 0
    }

    public func close() {
        socket.close()
    }
}
