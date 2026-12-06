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

import Darwin

/// A type-safe wrapper around a BSD address family (`AF_*`).
///
/// `Socket` uses this type for its `domain` argument. Keeping the address family
/// distinct from the socket type makes accidental argument transposition a
/// compile-time error. For example, this does not compile:
///
/// ```swift
/// try Socket(domain: .dgram, type: .inet)
/// ```
///
/// Use the raw-value initializer for uncommon or platform-specific address
/// families that do not have a named constant here.
public struct AddressFamily: RawRepresentable, Sendable, Equatable, Hashable {
    public typealias RawValue = Int32

    /// The underlying Darwin `AF_*` value.
    public let rawValue: Int32

    /// Creates an address family from a raw Darwin `AF_*` value.
    ///
    /// - Parameter rawValue: The raw address family constant.
    public init(rawValue: Int32) {
        self.rawValue = rawValue
    }

    /// `AF_UNSPEC`: unspecified address family.
    public static let unspec = AddressFamily(rawValue: AF_UNSPEC)

    /// `AF_UNIX`: local inter-process communication.
    public static let local = AddressFamily(rawValue: AF_UNIX)

    /// `AF_INET`: IPv4.
    public static let inet = AddressFamily(rawValue: AF_INET)

    /// `AF_INET6`: IPv6.
    public static let inet6 = AddressFamily(rawValue: AF_INET6)

    /// `AF_LINK`: link-layer interface information.
    public static let link = AddressFamily(rawValue: AF_LINK)
}

/// A type-safe wrapper around a BSD socket type (`SOCK_*`).
///
/// `Socket` uses this type for its `type` argument. This prevents mistakes such
/// as passing an address family where a socket type is expected.
///
/// Use the raw-value initializer for uncommon or platform-specific socket types
/// that do not have a named constant here.
public struct SocketType: RawRepresentable, Sendable, Equatable, Hashable {
    public typealias RawValue = Int32

    /// The underlying Darwin `SOCK_*` value.
    public let rawValue: Int32

    /// Creates a socket type from a raw Darwin `SOCK_*` value.
    ///
    /// - Parameter rawValue: The raw socket type constant.
    public init(rawValue: Int32) {
        self.rawValue = rawValue
    }

    /// `SOCK_STREAM`: sequenced, reliable, two-way byte stream.
    public static let stream = SocketType(rawValue: SOCK_STREAM)

    /// `SOCK_DGRAM`: connectionless, unreliable datagrams.
    public static let dgram = SocketType(rawValue: SOCK_DGRAM)

    /// `SOCK_RAW`: raw network-protocol access.
    public static let raw = SocketType(rawValue: SOCK_RAW)

    /// `SOCK_RDM`: reliably delivered message datagrams.
    public static let rdm = SocketType(rawValue: SOCK_RDM)

    /// `SOCK_SEQPACKET`: sequenced, reliable, connection-based datagrams.
    public static let seqPacket = SocketType(rawValue: SOCK_SEQPACKET)
}
