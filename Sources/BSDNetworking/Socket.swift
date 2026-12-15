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

/// A thin, production-oriented wrapper around a BSD socket file descriptor.
///
/// This class exposes the native BSD socket API with Swift error handling. It is
/// intentionally low-level: there is no `Network.framework`-style abstraction hiding
/// interface indices, broadcast addresses, ancillary control messages, or raw socket
/// options. You use it exactly as you would use `socket()`, `bind()`, `recvmsg()`,
/// `sendmsg()`, and `setsockopt()` in C.
public final class Socket: @unchecked Sendable {
    public let fd: Int32

    private let lock = NSLock()
    private var _isClosed = false

    public var isClosed: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isClosed
    }

    /// Create a new BSD socket using strongly typed parameters.
    ///
    /// This overload provides compile-time type safety: the address family and
    /// socket type cannot be accidentally transposed. For example, this does not
    /// compile:
    ///
    /// ```swift
    /// try Socket(domain: .dgram, type: .inet)
    /// ```
    ///
    /// Use the raw `Int32` overload only for uncommon or platform-specific
    /// constants that are not represented by `AddressFamily` or `SocketType`.
    ///
    /// - Parameters:
    ///   - domain: The address family (for example, `.inet` or `.inet6`).
    ///   - type: The socket type (for example, `.stream` or `.dgram`).
    ///   - protocol: Protocol number (for example, `IPPROTO_TCP`, `IPPROTO_UDP`, or `0`).
    public convenience init(domain: AddressFamily, type: SocketType, protocol: Int32 = 0) throws {
        try self.init(domain: domain.rawValue, type: type.rawValue, protocol: `protocol`)
    }

    /// Create a new BSD socket from raw C values.
    ///
    /// This catch-all overload is retained for source compatibility and for
    /// uncommon or platform-specific constants. Prefer the typed overload when
    /// possible.
    ///
    /// - Parameters:
    ///   - domain: Address family (e.g. `AF_INET`, `AF_INET6`, `AF_UNIX`).
    ///   - type: Socket type (e.g. `SOCK_STREAM`, `SOCK_DGRAM`, `SOCK_RAW`).
    ///   - protocol: Protocol (e.g. `IPPROTO_TCP`, `IPPROTO_UDP`, `0` for default).
    public init(domain: Int32, type: Int32, protocol: Int32 = 0) throws {
        fd = Darwin.socket(domain, type, `protocol`)
        guard fd >= 0 else {
            let err = errno
            throw BSDNetworkError.socketCreationFailed(
                domain: domain,
                type: type,
                protocol: `protocol`,
                errno: err
            )
        }
    }

    internal init(existingFD fd: Int32) {
        self.fd = fd
        self._isClosed = false
    }

    deinit {
        if !isClosed { close() }
    }

    /// Close the underlying file descriptor.
    public func close() {
        lock.lock()
        defer { lock.unlock() }
        guard !_isClosed else { return }
        _isClosed = true
        Darwin.close(fd)
    }

    private func assertOpen() throws {
        if isClosed { throw BSDNetworkError.socketClosed }
    }

    // MARK: - Socket options

    /// Set an integer-valued socket option (e.g. `SO_REUSEADDR`, `IP_PKTINFO`).
    public func setIntOption(
        _ name: SocketOptionName, level: SocketOptionLevel = .socket, value: Int32
    ) throws {
        try assertOpen()
        var value = value
        let result = withUnsafePointer(to: &value) { ptr in
            Darwin.setsockopt(fd, level.rawValue, name.rawValue, ptr, socklen_t(MemoryLayout<Int32>.size))
        }
        guard result == 0 else {
            let err = errno
            throw BSDNetworkError.optionFailed(level: level.rawValue, option: name.rawValue, errno: err)
        }
    }

    /// Get an integer-valued socket option.
    public func getIntOption(_ name: SocketOptionName, level: SocketOptionLevel = .socket) throws -> Int32 {
        try assertOpen()
        var value: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        let result = withUnsafeMutablePointer(to: &value) { ptr in
            Darwin.getsockopt(fd, level.rawValue, name.rawValue, ptr, &len)
        }
        guard result == 0 else {
            let err = errno
            throw BSDNetworkError.optionFailed(level: level.rawValue, option: name.rawValue, errno: err)
        }
        return value
    }

    /// Set a socket option whose value is a trivial C struct (e.g. `linger`, `timeval`, `ip_mreq`).
    public func setValueOption<Value>(
        _ name: SocketOptionName, level: SocketOptionLevel = .socket, value: Value
    ) throws {
        try assertOpen()
        var value = value
        let result = withUnsafePointer(to: &value) { ptr in
            Darwin.setsockopt(fd, level.rawValue, name.rawValue, ptr, socklen_t(MemoryLayout<Value>.size))
        }
        guard result == 0 else {
            let err = errno
            throw BSDNetworkError.optionFailed(level: level.rawValue, option: name.rawValue, errno: err)
        }
    }

    /// Set a raw socket option using an `UnsafeRawBufferPointer`.
    public func setRawOption(level: Int32, option: Int32, value: UnsafeRawBufferPointer) throws {
        try assertOpen()
        let result = Darwin.setsockopt(fd, level, option, value.baseAddress, socklen_t(value.count))
        guard result == 0 else {
            let err = errno
            throw BSDNetworkError.optionFailed(level: level, option: option, errno: err)
        }
    }

    /// Get a raw socket option into an `UnsafeMutableRawBufferPointer`.
    public func getRawOption(
        level: Int32, option: Int32, value: UnsafeMutableRawBufferPointer,
        length: UnsafeMutablePointer<socklen_t>
    ) throws {
        try assertOpen()
        let result = Darwin.getsockopt(fd, level, option, value.baseAddress, length)
        guard result == 0 else {
            let err = errno
            throw BSDNetworkError.optionFailed(level: level, option: option, errno: err)
        }
    }

    // MARK: - Convenience option helpers

    public func enableBroadcast() throws {
        try setIntOption(.broadcast, value: 1)
    }

    public func enableReuseAddress() throws {
        try setIntOption(.reuseAddress, value: 1)
    }

    public func enableReusePort() throws {
        // SO_REUSEPORT is not available on all Darwin variants (e.g. older iOS/tvOS).
        // Use a runtime check: try to set, ignore ENOPROTOOPT.
        do {
            try setIntOption(.reusePort, value: 1)
        } catch let err as BSDNetworkError {
            if case .optionFailed(_, _, let code) = err, code == ENOPROTOOPT {
                return  // silently ignore
            }
            throw err
        }
    }

    public func enableKeepAlive() throws {
        try setIntOption(.keepAlive, value: 1)
    }

    public func disableKeepAlive() throws {
        try setIntOption(.keepAlive, value: 0)
    }

    /// Enable `IP_PKTINFO` so `recvmsg` returns the destination interface index and address.
    public func enableIPv4PacketInfo() throws {
        try setIntOption(.ipPacketInfo, level: .ip, value: 1)
    }

    /// Enable `IP_RECVIF` so `recvmsg` returns the ingress interface index (`sockaddr_dl`).
    public func enableIPv4RecvIf() throws {
        try setIntOption(.ipReceiveInterface, level: .ip, value: 1)
    }

    /// Enable `IPV6_PKTINFO` for IPv6 ancillary data.
    public func enableIPv6PacketInfo() throws {
        try setIntOption(.ipv6PacketInfo, level: .ipv6, value: 1)
    }

    /// Enable `IPV6_RECVHOPLIMIT` for IPv6 ancillary data.
    public func enableIPv6RecvHopLimit() throws {
        try setIntOption(.ipv6ReceiveHopLimit, level: .ipv6, value: 1)
    }

    /// Enable `IPV6_RECVPKTINFO` for IPv6 ancillary data.
    public func enableIPv6RecvPacketInfo() throws {
        try setIntOption(.ipv6ReceivePacketInfo, level: .ipv6, value: 1)
    }

    public func enableTCPNoDelay() throws {
        try setIntOption(.tcpNoDelay, level: .tcp, value: 1)
    }

    public func setReceiveBufferSize(_ bytes: Int32) throws {
        try setIntOption(.receiveBuffer, value: bytes)
    }

    public func setSendBufferSize(_ bytes: Int32) throws {
        try setIntOption(.sendBuffer, value: bytes)
    }

    public func setReceiveTimeout(_ interval: timeval) throws {
        try setValueOption(.receiveTimeout, value: interval)
    }

    public func setSendTimeout(_ interval: timeval) throws {
        try setValueOption(.sendTimeout, value: interval)
    }

    public func setLinger(enabled: Bool, seconds: Int32) throws {
        let lingerOpt = linger(l_onoff: enabled ? 1 : 0, l_linger: seconds)
        try setValueOption(.linger, value: lingerOpt)
    }

    public func setIPTTL(_ ttl: Int32) throws {
        try setIntOption(.ipTTL, level: .ip, value: ttl)
    }

    public func joinIPv4MulticastGroup(
        _ group: in_addr, interface: in_addr = in_addr(s_addr: INADDR_ANY)
    ) throws {
        let membership = ip_mreq(imr_multiaddr: group, imr_interface: interface)
        try setValueOption(.ipAddMembership, level: .ip, value: membership)
    }

    public func leaveIPv4MulticastGroup(
        _ group: in_addr, interface: in_addr = in_addr(s_addr: INADDR_ANY)
    ) throws {
        let membership = ip_mreq(imr_multiaddr: group, imr_interface: interface)
        try setValueOption(.ipDropMembership, level: .ip, value: membership)
    }

    // MARK: - Bind / connect / listen / accept

    public func bind(to address: SocketAddress) throws {
        try assertOpen()
        try address.withSockaddrPointer { ptr, length in
            let result = Darwin.bind(fd, ptr, length)
            guard result == 0 else {
                let err = errno
                throw BSDNetworkError.bindFailed(errno: err)
            }
        }
    }

    public func connect(to address: SocketAddress) throws {
        try assertOpen()
        try address.withSockaddrPointer { ptr, length in
            let result = Darwin.connect(fd, ptr, length)
            guard result == 0 else {
                let err = errno
                throw BSDNetworkError.connectFailed(errno: err)
            }
        }
    }

    public func listen(backlog: Int32 = 128) throws {
        try assertOpen()
        let result = Darwin.listen(fd, backlog)
        guard result == 0 else {
            let err = errno
            throw BSDNetworkError.listenFailed(errno: err)
        }
    }

    public func accept() throws -> (Socket, SocketAddress) {
        try assertOpen()
        var peer = sockaddr_storage()
        var peerLen = socklen_t(MemoryLayout<sockaddr_storage>.size)

        let clientFD = withUnsafeMutablePointer(to: &peer) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                Darwin.accept(fd, sockaddrPtr, &peerLen)
            }
        }

        guard clientFD >= 0 else {
            let err = errno
            throw BSDNetworkError.acceptFailed(errno: err)
        }

        let clientSocket = Socket(existingFD: clientFD)
        let address = withUnsafePointer(to: &peer) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                SocketAddress(copying: sockaddrPtr, length: peerLen)
            }
        }
        return (clientSocket, address)
    }

    // MARK: - Basic send / receive

    /// Send data. If `address` is nil, uses `send()` (connected socket). Otherwise uses `sendto()`.
    public func send(_ data: Data, to address: SocketAddress? = nil, flags: Int32 = 0) throws -> Int {
        try assertOpen()

        return try data.withUnsafeBytes { rawBufferPtr in
            guard let baseAddress = rawBufferPtr.baseAddress else {
                if data.isEmpty { return 0 }
                throw BSDNetworkError.invalidAddress
            }

            if let address = address {
                var destStorage = address.storage
                let destLen = address.length
                let result = withUnsafeMutablePointer(to: &destStorage) { ptr in
                    ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                        Darwin.sendto(fd, baseAddress, rawBufferPtr.count, flags, sockaddrPtr, destLen)
                    }
                }
                guard result >= 0 else {
                    let err = errno
                    throw BSDNetworkError.sendFailed(errno: err)
                }
                return Int(result)
            } else {
                let result = Darwin.send(fd, baseAddress, rawBufferPtr.count, flags)
                guard result >= 0 else {
                    let err = errno
                    throw BSDNetworkError.sendFailed(errno: err)
                }
                return Int(result)
            }
        }
    }

    /// Receive one datagram using `recvfrom()`. Returns payload and sender address.
    public func receive(maxSize: Int = 65535, flags: Int32 = 0) throws -> (Data, SocketAddress) {
        try assertOpen()

        var buffer = [UInt8](repeating: 0, count: maxSize)

        return try buffer.withUnsafeMutableBytes { rawBufferPtr in
            guard let baseAddress = rawBufferPtr.baseAddress else {
                throw BSDNetworkError.invalidAddress
            }

            var sender = sockaddr_storage()
            var senderLen = socklen_t(MemoryLayout<sockaddr_storage>.size)

            let byteCount = withUnsafeMutablePointer(to: &sender) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                    Darwin.recvfrom(fd, baseAddress, maxSize, flags, sockaddrPtr, &senderLen)
                }
            }

            guard byteCount >= 0 else {
                let err = errno
                throw BSDNetworkError.receiveFailed(errno: err)
            }

            let payload = Data(bytes: baseAddress, count: Int(byteCount))
            let address = withUnsafePointer(to: &sender) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                    SocketAddress(copying: sockaddrPtr, length: senderLen)
                }
            }

            return (payload, address)
        }
    }

    /// Synchronous receive with ancillary data (control messages).
    ///
    /// This is a convenience wrapper around `recvmsg()` that returns a tuple
    /// matching the `UDPServer.receiveSync()` signature for API consistency.
    public func receiveSync(maxSize: Int = 65535, flags: Int32 = 0) throws -> (
        Data, SocketAddress, [SocketControlMessage]
    ) {
        let message = try recvmsg(maxSize: maxSize, flags: flags)
        let addr = message.address ?? SocketAddress(ipv4Address: in_addr(s_addr: 0), port: 0)
        return (message.payload, addr, message.controlMessages)
    }

    // MARK: - Advanced sendmsg / recvmsg with ancillary data

    /// Send a message, optionally attaching ancillary control messages (e.g. `IP_PKTINFO`).
    public func sendmsg(_ message: SocketMessage) throws -> Int {
        try assertOpen()

        return try message.payload.withUnsafeBytes { rawBufferPtr in
            guard let baseAddress = rawBufferPtr.baseAddress else {
                if message.payload.isEmpty { return 0 }
                throw BSDNetworkError.invalidAddress
            }

            var iov = iovec(
                iov_base: UnsafeMutableRawPointer(mutating: baseAddress),
                iov_len: rawBufferPtr.count
            )

            var destStorage = message.address?.storage ?? sockaddr_storage()
            let destLen = message.address?.length ?? 0

            return try withUnsafeMutablePointer(to: &iov) { iovPtr in
                return try withUnsafeMutablePointer(to: &destStorage) { destPtr in
                    var msghdr = msghdr()
                    msghdr.msg_name = UnsafeMutableRawPointer(destPtr)
                    msghdr.msg_namelen = destLen
                    msghdr.msg_iov = iovPtr
                    msghdr.msg_iovlen = 1

                    let controlMessages = message.controlMessages
                    if controlMessages.isEmpty {
                        msghdr.msg_control = nil
                        msghdr.msg_controllen = 0

                        let bytesSent = Darwin.sendmsg(fd, &msghdr, 0)
                        guard bytesSent >= 0 else {
                            let err = errno
                            throw BSDNetworkError.sendFailed(errno: err)
                        }
                        return Int(bytesSent)
                    } else {
                        let space = controlSpace(for: controlMessages)
                        var controlBuffer = [UInt8](repeating: 0, count: space)
                        return try controlBuffer.withUnsafeMutableBytes { controlBufferPtr in
                            serialize(controlMessages: controlMessages, into: controlBufferPtr, msghdr: &msghdr)

                            let bytesSent = Darwin.sendmsg(fd, &msghdr, 0)
                            guard bytesSent >= 0 else {
                                let err = errno
                                throw BSDNetworkError.sendFailed(errno: err)
                            }
                            return Int(bytesSent)
                        }
                    }
                }
            }
        }
    }

    /// Receive one message using `recvmsg()`, including ancillary control data.
    ///
    /// This is the primary mechanism for extracting `IP_RECVIF` (ingress interface)
    /// and `IP_PKTINFO` (destination interface/address) metadata.
    ///
    /// Implements dynamic buffer growth: if `MSG_CTRUNC` is reported, the control
    /// buffer is doubled and the call is retried until all ancillary data fits.
    public func recvmsg(maxSize: Int = 65535, flags: Int32 = 0) throws -> SocketMessage {
        try assertOpen()
        var buffer = [UInt8](repeating: 0, count: maxSize)

        // Initial control buffer size: enough for common IPv4/IPv6 ancillary data.
        var controlBufferSize =
            CMSG_SPACE(MemoryLayout<in_pktinfo>.size) + CMSG_SPACE(MemoryLayout<sockaddr_dl>.size)
            + CMSG_SPACE(MemoryLayout<in6_pktinfo>.size)

        return try buffer.withUnsafeMutableBytes { rawBufferPtr in
            guard let baseAddress = rawBufferPtr.baseAddress else {
                throw BSDNetworkError.invalidAddress
            }

            var iov = iovec(
                iov_base: baseAddress,
                iov_len: maxSize
            )
            var sender = sockaddr_storage()

            return try withUnsafeMutablePointer(to: &iov) { iovPtr in
                return try withUnsafeMutablePointer(to: &sender) { senderPtr in
                    var msghdr = msghdr()
                    msghdr.msg_name = UnsafeMutableRawPointer(senderPtr)
                    msghdr.msg_namelen = socklen_t(MemoryLayout<sockaddr_storage>.size)
                    msghdr.msg_iov = iovPtr
                    msghdr.msg_iovlen = 1

                    // Loop to handle MSG_CTRUNC by growing the control buffer.
                    while true {
                        var controlBuffer = [UInt8](repeating: 0, count: controlBufferSize)
                        let byteCount = try controlBuffer.withUnsafeMutableBytes { controlBufferPtr -> Int in
                            msghdr.msg_control = controlBufferPtr.baseAddress
                            msghdr.msg_controllen = socklen_t(controlBufferSize)

                            let rc = Darwin.recvmsg(fd, &msghdr, flags)
                            guard rc >= 0 else {
                                let err = errno
                                throw BSDNetworkError.receiveFailed(errno: err)
                            }
                            return Int(rc)
                        }

                        // If control data was truncated, grow buffer and retry.
                        if (msghdr.msg_flags & MSG_CTRUNC) != 0 {
                            controlBufferSize *= 2
                            continue
                        }

                        let payload = Data(bytes: baseAddress, count: byteCount)

                        let address: SocketAddress?
                        if byteCount > 0 || msghdr.msg_namelen > 0 {
                            let sockaddrPtr = UnsafeRawPointer(senderPtr).assumingMemoryBound(to: sockaddr.self)
                            address = SocketAddress(copying: sockaddrPtr, length: msghdr.msg_namelen)
                        } else {
                            address = nil
                        }

                        let controlMessages = parse(controlMessagesFrom: &msghdr)

                        return SocketMessage(
                            payload: payload,
                            address: address,
                            controlMessages: controlMessages
                        )
                    }
                }
            }
        }
    }

    // MARK: - File descriptor control

    /// Enable or disable non-blocking I/O via `fcntl` (`O_NONBLOCK`).
    ///
    /// Note: This implementation uses a non-atomic read-modify-write sequence.
    /// It is safe only when called from a single thread. For true atomicity
    /// on macOS 10.16+/iOS 14+, create the socket with `SOCK_NONBLOCK`.
    public func setNonBlocking(_ nonBlocking: Bool) throws {
        try assertOpen()
        let flags = Darwin.fcntl(fd, F_GETFL)
        guard flags >= 0 else {
            let err = errno
            throw BSDNetworkError.fcntlFailed(errno: err)
        }

        var newFlags = flags
        if nonBlocking {
            newFlags |= O_NONBLOCK
        } else {
            newFlags &= ~O_NONBLOCK
        }

        let result = Darwin.fcntl(fd, F_SETFL, newFlags)
        guard result == 0 else {
            let err = errno
            throw BSDNetworkError.fcntlFailed(errno: err)
        }
    }

    /// Query the local socket name via `getsockname()`.
    public func getLocalAddress() throws -> SocketAddress {
        try assertOpen()
        var storage = sockaddr_storage()
        var len = socklen_t(MemoryLayout<sockaddr_storage>.size)

        let result = withUnsafeMutablePointer(to: &storage) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                Darwin.getsockname(fd, sockaddrPtr, &len)
            }
        }
        guard result == 0 else {
            let err = errno
            throw BSDNetworkError.receiveFailed(errno: err)
        }

        return withUnsafePointer(to: &storage) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                SocketAddress(copying: sockaddrPtr, length: len)
            }
        }
    }

    /// Query the peer socket name via `getpeername()`.
    public func getPeerAddress() throws -> SocketAddress {
        try assertOpen()
        var storage = sockaddr_storage()
        var len = socklen_t(MemoryLayout<sockaddr_storage>.size)

        let result = withUnsafeMutablePointer(to: &storage) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                Darwin.getpeername(fd, sockaddrPtr, &len)
            }
        }
        guard result == 0 else {
            let err = errno
            throw BSDNetworkError.receiveFailed(errno: err)
        }

        return withUnsafePointer(to: &storage) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                SocketAddress(copying: sockaddrPtr, length: len)
            }
        }
    }
    /// Bind the socket to a specific interface index (macOS specific `IP_BOUND_IF`).
    public func bindToInterface(_ ifIndex: UInt32) throws {
        try assertOpen()
        var index = ifIndex
        let result = withUnsafePointer(to: &index) { ptr in
            Darwin.setsockopt(fd, IPPROTO_IP, 25, ptr, socklen_t(MemoryLayout<UInt32>.size))
        }
        guard result == 0 else {
            let err = errno
            throw BSDNetworkError.optionFailed(level: IPPROTO_IP, option: 25, errno: err)
        }
    }
}
