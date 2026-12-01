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

/// Discovers network interfaces via `getifaddrs()` so you can map an interface index
/// back to a BSD name (e.g. "en0") and inspect its assigned addresses.
public final class InterfaceEnumerator {
    public static func allInterfaces() throws -> [NetworkInterface] {
        var ifaddrsPtr: UnsafeMutablePointer<ifaddrs>? = nil
        guard Darwin.getifaddrs(&ifaddrsPtr) == 0 else {
            throw BSDNetworkError.receiveFailed(errno: errno)
        }
        defer { Darwin.freeifaddrs(ifaddrsPtr) }

        var interfacesByIndex: [UInt32: NetworkInterface] = [:]

        var cursor = ifaddrsPtr
        while let node = cursor {
            let ifa = node.pointee
            let name = String(cString: ifa.ifa_name)
            let index = UInt32(Darwin.if_nametoindex(name))

            if interfacesByIndex[index] == nil {
                interfacesByIndex[index] = NetworkInterface(
                    name: name,
                    index: index,
                    flags: UInt32(ifa.ifa_flags),
                    addresses: []
                )
            }

            if let addrPtr = ifa.ifa_addr {
                let storage = copySockaddrToStorage(addrPtr)

                var netmask: sockaddr_storage? = nil
                if let maskPtr = ifa.ifa_netmask {
                    netmask = copySockaddrToStorage(maskPtr)
                }

                var destination: sockaddr_storage? = nil
                if let dstPtr = ifa.ifa_dstaddr {
                    destination = copySockaddrToStorage(dstPtr)
                }

                let ifaceAddress = NetworkInterfaceAddress(
                    address: storage,
                    netmask: netmask,
                    destination: destination
                )
                interfacesByIndex[index]?.addresses.append(ifaceAddress)
            }

            cursor = ifa.ifa_next
        }

        return Array(interfacesByIndex.values).sorted { $0.name < $1.name }
    }

    /// Return the first IPv4 address assigned to the interface with the given index.
    public static func ipv4Address(forInterface index: UInt32) throws -> in_addr? {
        let interfaces = try allInterfaces()
        guard let iface = interfaces.first(where: { $0.index == index }) else {
            throw BSDNetworkError.interfaceNotFound(index: index)
        }
        for addr in iface.addresses {
            if addr.address.ss_family == UInt8(AF_INET) {
                return withUnsafePointer(to: addr.address) { ptr in
                    ptr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
                }
            }
        }
        return nil
    }

    /// Copy a raw `sockaddr` into a `sockaddr_storage` with proper length validation.
    ///
    /// For known families (AF_INET, AF_INET6, AF_LINK) we use the exact struct size.
    /// For unknown families we **skip** the address instead of relying on `sa_len`,
    /// which may be zero or garbage on some platforms.
    private static func copySockaddrToStorage(_ ptr: UnsafePointer<sockaddr>) -> sockaddr_storage {
        var storage = sockaddr_storage()
        let family = Int32(ptr.pointee.sa_family)

        // Determine the expected length for known address families.
        let expectedLen: Int
        switch family {
        case AF_INET:
            expectedLen = MemoryLayout<sockaddr_in>.size
        case AF_INET6:
            expectedLen = MemoryLayout<sockaddr_in6>.size
        case AF_LINK:
            expectedLen = MemoryLayout<sockaddr_dl>.size
        default:
            // Unknown family: do not trust `sa_len`. Return a zeroed storage
            // so the caller can detect an invalid address via `ss_family == 0`.
            return sockaddr_storage()
        }

        // Sanity-check the kernel-provided `sa_len` (if present) against our expectation.
        let kernelLen = Int(ptr.pointee.sa_len)
        let copyLen = (kernelLen > 0 && kernelLen <= expectedLen) ? kernelLen : expectedLen

        // Copy only up to the size of sockaddr_storage to avoid buffer overflow.
        let safeLen = min(copyLen, MemoryLayout<sockaddr_storage>.size)
        withUnsafePointer(to: ptr.pointee) { src in
            memcpy(&storage, src, safeLen)
        }
        return storage
    }
}
