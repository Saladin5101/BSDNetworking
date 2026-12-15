/**
  * BSDNetworking - A Network Framework in Swift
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

import Darwin
import Foundation

/// A UDP server that supports receiving broadcast packets with interface metadata
/// via `recvmsg` and `IP_RECVIF`/`IP_PKTINFO`.
public final class UDPServer: @unchecked Sendable {
    private typealias Packet = (Data, SocketAddress, [SocketControlMessage])

    private let socket: Socket
    private let receiveBufferSize: Int
    private let queue = DispatchQueue(label: "com.bsdnetworking.udpserver", qos: .userInitiated)

    // Accessed only on queue. Removing an entry gives that path sole ownership of completion.
    private var pendingReceives: [UUID: (Result<Packet, Error>) -> Void] = [:]

    public init(port: UInt16, receiveBufferSize: Int = 65535) throws {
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
    }

    /// Receive a single packet with full ancillary data asynchronously.
    /// Cancelling the task stops this receive without closing the server.
    public func receive() async throws -> (Data, SocketAddress, [SocketControlMessage]) {
        try Task.checkCancellation()
        let id = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    self.startReceive(id, continuation: continuation)
                }
                // Cancellation may have queued its callback before registration was queued.
                if Task.isCancelled {
                    cancelReceive(id)
                }
            }
        } onCancel: {
            self.cancelReceive(id)
        }
    }

    private func startReceive(_ id: UUID, continuation: CheckedContinuation<Packet, Error>) {
        guard !socket.isClosed else {
            continuation.resume(throwing: BSDNetworkError.socketClosed)
            return
        }

        // Give the dispatch source its own descriptor, which must stay open until
        // its cancellation handler runs, even if close() closes the server socket.
        let fd = Darwin.dup(socket.fd)
        guard fd >= 0 else {
            continuation.resume(throwing: BSDNetworkError.receiveFailed(errno: errno))
            return
        }

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setCancelHandler { _ = Darwin.close(fd) }
        source.setEventHandler {
            do {
                // Another receive may have consumed the datagram that made the socket readable.
                let packet = try self.receivePacket(flags: MSG_DONTWAIT)
                self.finishReceive(id, with: .success(packet))
            } catch BSDNetworkError.receiveFailed(let code)
                where code == EAGAIN || code == EWOULDBLOCK || code == EINTR
            {
                return
            } catch {
                self.finishReceive(id, with: .failure(error))
            }
        }
        pendingReceives[id] = { result in
            source.cancel()
            continuation.resume(with: result)
        }
        source.resume()
    }

    private func cancelReceive(_ id: UUID) {
        queue.async {
            self.finishReceive(id, with: .failure(CancellationError()))
        }
    }

    private func finishReceive(_ id: UUID, with result: Result<Packet, Error>) {
        pendingReceives.removeValue(forKey: id)?(result)
    }

    /// Receive a packet synchronously (blocking). Useful inside your own loops.
    public func receiveSync() throws -> (Data, SocketAddress, [SocketControlMessage]) {
        try receivePacket(flags: 0)
    }

    private func receivePacket(flags: Int32) throws -> Packet {
        let message = try socket.recvmsg(maxSize: receiveBufferSize, flags: flags)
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

    /// Send a broadcast reply to the server's bound port on the given interface.
    /// DHCP replies must use the overload with `targetPort: 68`.
    public func sendBroadcast(_ data: Data, fromInterfaceIndex: UInt32) throws {
        try sendBroadcast(data, fromInterfaceIndex: fromInterfaceIndex, targetPort: getBoundPort())
    }

    /// Send a broadcast reply to 255.255.255.255 on the given interface and destination port.
    /// Throws if the interface lookup fails or the interface has no IPv4 address.
    public func sendBroadcast(_ data: Data, fromInterfaceIndex: UInt32, targetPort: UInt16) throws {
        guard fromInterfaceIndex != 0 else {
            throw BSDNetworkError.interfaceNotFound(index: fromInterfaceIndex)
        }
        guard let ip = try InterfaceEnumerator.ipv4Address(forInterface: fromInterfaceIndex) else {
            throw BSDNetworkError.sendFailed(errno: EADDRNOTAVAIL)
        }

        let addr = SocketAddress(ipv4Address: in_addr(s_addr: INADDR_BROADCAST), port: targetPort)
        var message = SocketMessage(payload: data, address: addr)

        var pktinfo = in_pktinfo()
        pktinfo.ipi_ifindex = fromInterfaceIndex
        pktinfo.ipi_spec_dst = ip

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
        queue.sync {
            socket.close()
            let ids = Array(pendingReceives.keys)
            for id in ids {
                finishReceive(id, with: .failure(BSDNetworkError.socketClosed))
            }
        }
    }
}
