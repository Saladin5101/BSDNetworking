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

    public init(port: UInt16, receiveBufferSize: Int = 65535) throws {
        self.port = port
        self.receiveBufferSize = receiveBufferSize

        // Create IPv4 UDP socket
        socket = try Socket(domain: AF_INET, type: SOCK_DGRAM, protocol: IPPROTO_UDP)

        // Allow binding to privileged ports (requires root or appropriate entitlement)
        // Allow address reuse for quick restarts
        try socket.enableReuseAddress()
        try socket.enableReusePort()

        // Enable broadcast reception
        try socket.enableBroadcast()

        // CRITICAL: Enable IP_RECVIF to get ingress interface index via recvmsg
        try socket.enableIPv4RecvIf()

        // CRITICAL: Enable IP_PKTINFO to get destination address/interface via recvmsg
        try socket.enableIPv4PacketInfo()

        // Bind to INADDR_ANY on the specified port
        let anyAddress = in_addr(s_addr: INADDR_ANY)
        let bindAddr = SocketAddress(ipv4Address: anyAddress, port: port)
        try socket.bind(to: bindAddr)

        // Set non-blocking for async integration
        try socket.setNonBlocking(true)
    }

    /// Receive a single packet with full ancillary data.
    ///
    /// Returns the payload, sender address, and control messages containing
    /// interface metadata (ingress interface via IP_RECVIF, destination via IP_PKTINFO).
    public func receive() async throws -> (Data, SocketAddress, [SocketControlMessage]) {
        return try await withCheckedThrowingContinuation { continuation in
            do {
                let message = try socket.recvmsg(maxSize: receiveBufferSize)
                let addr = message.address ?? SocketAddress(ipv4Address: in_addr(s_addr: 0), port: 0)
                continuation.resume(returning: (message.payload, addr, message.controlMessages))
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    /// Receive a packet synchronously (blocking).
    public func receiveSync() throws -> (Data, SocketAddress, [SocketControlMessage]) {
        let message = try socket.recvmsg(maxSize: receiveBufferSize)
        let addr = message.address ?? SocketAddress(ipv4Address: in_addr(s_addr: 0), port: 0)
        return (message.payload, addr, message.controlMessages)
    }

    /// Send a reply to a specific address on a specific interface.
    ///
    /// Use the `interfaceIndex` from received packet's `IP_RECVIF` or `IP_PKTINFO`
    /// to ensure the response goes out the correct interface.
    public func sendReply(_ data: Data, to address: SocketAddress, interfaceIndex: UInt32? = nil) throws {
        var message = SocketMessage(payload: data, address: address)

        if let ifIndex = interfaceIndex {
            // Attach IP_PKTINFO to specify outgoing interface
            var pktinfo = in_pktinfo()
            if let ipv4 = address.ipv4 {
                pktinfo.ipi_addr = ipv4.address
            }
            pktinfo.ipi_ifindex = ifIndex
            pktinfo.ipi_spec_dst = in_addr(s_addr: 0)

            let pktinfoData = withUnsafeBytes(of: pktinfo) { Data($0) }
            let controlMsg = SocketControlMessage(level: IPPROTO_IP, type: IP_PKTINFO, data: pktinfoData)
            message.controlMessages = [controlMsg]
        }

        _ = try socket.sendmsg(message)
    }

    /// Send a broadcast reply (e.g., DHCP OFFER/ACK to 255.255.255.255).
    public func sendBroadcast(_ data: Data, fromInterfaceIndex: UInt32) throws {
        let broadcastAddr = in_addr(s_addr: INADDR_BROADCAST)
        let addr = SocketAddress(ipv4Address: broadcastAddr, port: port)

        var message = SocketMessage(payload: data, address: addr)

        // Specify the outgoing interface via IP_PKTINFO
        var pktinfo = in_pktinfo()
        pktinfo.ipi_addr = in_addr(s_addr: 0) // Let kernel fill source
        pktinfo.ipi_ifindex = fromInterfaceIndex
        pktinfo.ipi_spec_dst = in_addr(s_addr: 0)

        let pktinfoData = withUnsafeBytes(of: pktinfo) { Data($0) }
        let controlMsg = SocketControlMessage(level: IPPROTO_IP, type: IP_PKTINFO, data: pktinfoData)
        message.controlMessages = [controlMsg]

        _ = try socket.sendmsg(message)
    }

    /// Get the local port we're bound to (useful if port 0 was requested).
    public func getBoundPort() throws -> UInt16 {
        let localAddr = try socket.getLocalAddress()
        return localAddr.ipv4?.port ?? 0
    }

    public func close() {
        socket.close()
    }
}
