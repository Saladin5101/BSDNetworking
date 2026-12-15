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

/// A Swift wrapper around a BSD protocol address stored in `sockaddr_storage`.
///
/// Supports IPv4 (`AF_INET`), IPv6 (`AF_INET6`), and raw storage for any other
/// address family (including `AF_UNIX` and `AF_LINK`).
public struct SocketAddress: Sendable, Equatable {
    public static func == (lhs: SocketAddress, rhs: SocketAddress) -> Bool {
        guard lhs.length == rhs.length else { return false }
        var lStorage = lhs.storage
        var rStorage = rhs.storage
        return memcmp(&lStorage, &rStorage, Int(lhs.length)) == 0
    }

    public var storage: sockaddr_storage
    public var length: socklen_t

    /// Create an IPv4 address from a numeric `in_addr` and port.
    public init(ipv4Address: in_addr, port: UInt16) {
        var sin = sockaddr_in()
        sin.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        sin.sin_family = sa_family_t(AF_INET)
        sin.sin_port = port.bigEndian
        sin.sin_addr = ipv4Address

        var storage = sockaddr_storage()
        withUnsafeMutablePointer(to: &storage) { storagePtr in
            storagePtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { dst in
                dst.pointee = sin
            }
        }
        self.storage = storage
        self.length = socklen_t(MemoryLayout<sockaddr_in>.size)
    }

    /// Create an IPv6 address from a numeric `in6_addr`, port, flowinfo, and scope ID.
    public init(ipv6Address: in6_addr, port: UInt16, flowinfo: UInt32 = 0, scopeId: UInt32 = 0) {
        var sin6 = sockaddr_in6()
        sin6.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        sin6.sin6_family = sa_family_t(AF_INET6)
        sin6.sin6_port = port.bigEndian
        sin6.sin6_flowinfo = flowinfo
        sin6.sin6_addr = ipv6Address
        sin6.sin6_scope_id = scopeId

        var storage = sockaddr_storage()
        withUnsafeMutablePointer(to: &storage) { storagePtr in
            storagePtr.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { dst in
                dst.pointee = sin6
            }
        }
        self.storage = storage
        self.length = socklen_t(MemoryLayout<sockaddr_in6>.size)
    }

    /// Create an IPv4 address from a dotted-quad string (e.g. `"192.168.1.1"`).
    /// Returns `nil` if the string cannot be parsed.
    public init?(ipv4String host: String, port: UInt16) {
        var sin = sockaddr_in()
        sin.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        sin.sin_family = sa_family_t(AF_INET)
        sin.sin_port = port.bigEndian

        var inAddr = in_addr()
        let result = host.withCString { ptr in
            inet_pton(AF_INET, ptr, &inAddr)
        }
        guard result == 1 else { return nil }
        sin.sin_addr = inAddr

        var storage = sockaddr_storage()
        withUnsafeMutablePointer(to: &storage) { storagePtr in
            storagePtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { dst in
                dst.pointee = sin
            }
        }
        self.storage = storage
        self.length = socklen_t(MemoryLayout<sockaddr_in>.size)
    }

    /// Create an IPv6 address from a textual address (e.g. `"::1"`).
    /// Returns `nil` if the string cannot be parsed.
    public init?(ipv6String host: String, port: UInt16, flowinfo: UInt32 = 0, scopeId: UInt32 = 0) {
        var sin6 = sockaddr_in6()
        sin6.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        sin6.sin6_family = sa_family_t(AF_INET6)
        sin6.sin6_port = port.bigEndian
        sin6.sin6_flowinfo = flowinfo
        sin6.sin6_scope_id = scopeId

        var in6Addr = in6_addr()
        let result = host.withCString { ptr in
            inet_pton(AF_INET6, ptr, &in6Addr)
        }
        guard result == 1 else { return nil }
        sin6.sin6_addr = in6Addr

        var storage = sockaddr_storage()
        withUnsafeMutablePointer(to: &storage) { storagePtr in
            storagePtr.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { dst in
                dst.pointee = sin6
            }
        }
        self.storage = storage
        self.length = socklen_t(MemoryLayout<sockaddr_in6>.size)
    }

    /// Copy a raw BSD `sockaddr` into Swift storage with length validation.
    ///
    /// - Parameters:
    ///   - ptr: Pointer to a `sockaddr` structure.
    ///   - length: Reported length of the address (from `recvfrom`, `getpeername`, etc.).
    /// - Precondition: `length` must not exceed `MemoryLayout<sockaddr_storage>.size`.
    public init(copying ptr: UnsafePointer<sockaddr>, length: socklen_t) {
        let maxLen = MemoryLayout<sockaddr_storage>.size
        let clampedLen = min(Int(length), maxLen)

        var storage = sockaddr_storage()
        memcpy(&storage, ptr, clampedLen)

        self.storage = storage
        // Store the clamped length so subsequent syscalls never read past the buffer.
        self.length = socklen_t(clampedLen)
    }

    /// The address family (e.g. `AF_INET`, `AF_INET6`).
    public var family: Int32 {
        Int32(storage.ss_family)
    }

    /// The port number in host byte order, if this is an IPv4 or IPv6 address.
    public var port: UInt16? {
        switch family {
        case Int32(AF_INET):
            return ipv4?.port
        case Int32(AF_INET6):
            return ipv6?.port
        default:
            return nil
        }
    }

    /// Execute a closure with a mutable `sockaddr` pointer bound to this address's storage.
    public func withSockaddrPointer<R>(_ body: (UnsafePointer<sockaddr>, socklen_t) throws -> R)
        rethrows -> R {
        try withUnsafePointer(to: storage) { ptr in
            try ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                try body(sockaddrPtr, length)
            }
        }
    }

    /// If this is an IPv4 address, return the address and port.
    public var ipv4: (address: in_addr, port: UInt16)? {
        guard family == Int32(AF_INET) else { return nil }
        return withUnsafePointer(to: storage) { ptr in
            ptr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { sin in
                (sin.pointee.sin_addr, sin.pointee.sin_port.bigEndian)
            }
        }
    }

    /// If this is an IPv6 address, return the address, port, flowinfo, and scope ID.
    public var ipv6: (address: in6_addr, port: UInt16, flowinfo: UInt32, scopeId: UInt32)? {
        guard family == Int32(AF_INET6) else { return nil }
        return withUnsafePointer(to: storage) { ptr in
            ptr.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { sin6 in
                (
                    sin6.pointee.sin6_addr,
                    sin6.pointee.sin6_port.bigEndian,
                    sin6.pointee.sin6_flowinfo,
                    sin6.pointee.sin6_scope_id
                )
            }
        }
    }
}
