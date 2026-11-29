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

/// Numeric socket option levels, matching the BSD socket API.
public struct SocketOptionLevel: RawRepresentable, Sendable, Equatable, Hashable {
    public let rawValue: Int32

    public init(rawValue: Int32) {
        self.rawValue = rawValue
    }

    public static let socket = SocketOptionLevel(rawValue: SOL_SOCKET)
    public static let ip = SocketOptionLevel(rawValue: IPPROTO_IP)
    public static let ipv6 = SocketOptionLevel(rawValue: IPPROTO_IPV6)
    public static let tcp = SocketOptionLevel(rawValue: IPPROTO_TCP)
    public static let udp = SocketOptionLevel(rawValue: IPPROTO_UDP)
}

/// Numeric socket option names, matching the BSD socket API.
public struct SocketOptionName: RawRepresentable, Sendable, Equatable, Hashable {
    public let rawValue: Int32

    public init(rawValue: Int32) {
        self.rawValue = rawValue
    }

    // SOL_SOCKET options
    public static let debug = SocketOptionName(rawValue: SO_DEBUG)
    public static let reuseAddress = SocketOptionName(rawValue: SO_REUSEADDR)
    public static let reusePort = SocketOptionName(rawValue: SO_REUSEPORT)
    public static let keepAlive = SocketOptionName(rawValue: SO_KEEPALIVE)
    public static let broadcast = SocketOptionName(rawValue: SO_BROADCAST)
    public static let linger = SocketOptionName(rawValue: SO_LINGER)
    public static let receiveBuffer = SocketOptionName(rawValue: SO_RCVBUF)
    public static let sendBuffer = SocketOptionName(rawValue: SO_SNDBUF)
    public static let receiveLowWater = SocketOptionName(rawValue: SO_RCVLOWAT)
    public static let sendLowWater = SocketOptionName(rawValue: SO_SNDLOWAT)
    public static let receiveTimeout = SocketOptionName(rawValue: SO_RCVTIMEO)
    public static let sendTimeout = SocketOptionName(rawValue: SO_SNDTIMEO)

    // IPPROTO_IP options
    public static let ipTTL = SocketOptionName(rawValue: IP_TTL)
    public static let ipReceiveTTL = SocketOptionName(rawValue: IP_RECVTTL)
    public static let ipReceiveInterface = SocketOptionName(rawValue: IP_RECVIF)
    public static let ipPacketInfo = SocketOptionName(rawValue: IP_PKTINFO)
    public static let ipMulticastTTL = SocketOptionName(rawValue: IP_MULTICAST_TTL)
    public static let ipMulticastLoop = SocketOptionName(rawValue: IP_MULTICAST_LOOP)
    public static let ipAddMembership = SocketOptionName(rawValue: IP_ADD_MEMBERSHIP)
    public static let ipDropMembership = SocketOptionName(rawValue: IP_DROP_MEMBERSHIP)

    // IPPROTO_IPV6 options - use constants available on macOS/iOS
    public static let ipv6PacketInfo = SocketOptionName(rawValue: 46 /* IPV6_PKTINFO*/ )
    public static let ipv6ReceiveHopLimit = SocketOptionName(rawValue: 51 /* IPV6_RECVHOPLIMIT */)
    public static let ipv6ReceivePacketInfo = SocketOptionName(rawValue: 61 /* IPV6_RECVPKTINFO */)

    // IPPROTO_TCP options
    public static let tcpNoDelay = SocketOptionName(rawValue: TCP_NODELAY)
}
