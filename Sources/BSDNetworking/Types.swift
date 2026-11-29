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

/// One layer-3 address attached to a network interface.
public struct NetworkInterfaceAddress: Sendable {
    public let address: sockaddr_storage
    public let netmask: sockaddr_storage?
    public let destination: sockaddr_storage? // point-to-point peer, if any

    public init(
        address: sockaddr_storage,
        netmask: sockaddr_storage?,
        destination: sockaddr_storage?
    ) {
        self.address = address
        self.netmask = netmask
        self.destination = destination
    }
}

/// A network interface as reported by `getifaddrs`.
public struct NetworkInterface: Sendable {
    public let name: String        // e.g. "en0"
    public let index: UInt32       // interface index (ifindex)
    public let flags: UInt32       // IFF_* flags
    public var addresses: [NetworkInterfaceAddress]

    public init(
        name: String,
        index: UInt32,
        flags: UInt32,
        addresses: [NetworkInterfaceAddress]
    ) {
        self.name = name
        self.index = index
        self.flags = flags
        self.addresses = addresses
    }
}
