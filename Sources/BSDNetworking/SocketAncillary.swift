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

/// One ancillary control message (`cmsghdr`) transported with a `recvmsg` or `sendmsg`.
public struct SocketControlMessage: Sendable, Equatable, Hashable {
    public let level: Int32
    public let type: Int32
    public let data: Data

    public init(level: Int32, type: Int32, data: Data) {
        self.level = level
        self.type = type
        self.data = data
    }
}

/// A complete socket message: payload, optional destination/source address, and ancillary control messages.
public struct SocketMessage: Sendable {
    public var payload: Data
    public var address: SocketAddress?
    public var controlMessages: [SocketControlMessage]

    public init(
        payload: Data,
        address: SocketAddress? = nil,
        controlMessages: [SocketControlMessage] = []
    ) {
        self.payload = payload
        self.address = address
        self.controlMessages = controlMessages
    }
}

// MARK: - CMSG macro helpers (Darwin provides these as macros, we wrap them)

/// Aligns the given length to the system's pointer alignment boundary.
@inline(__always)
internal func _CMSG_ALIGN(_ length: Int) -> Int {
    let alignSize = MemoryLayout<Int>.size  // 64-bit is 8 bytes
    return (length + alignSize - 1) & ~(alignSize - 1)
}

/// Size of `cmsghdr` without any data.
@inline(__always)
internal func CMSG_LEN(_ length: Int) -> Int {
    // CMSG_LEN from sys/socket.h: align(sizeof(cmsghdr)) + length
    let hdrSize = _CMSG_ALIGN(MemoryLayout<cmsghdr>.size)
    return hdrSize + length
}

/// Total space needed for a control message with given data length (includes alignment padding).
@inline(__always)
internal func CMSG_SPACE(_ length: Int) -> Int {
    // CMSG_SPACE from sys/socket.h: align(sizeof(cmsghdr)) + align(length)
    let hdrSize = _CMSG_ALIGN(MemoryLayout<cmsghdr>.size)
    let dataSize = _CMSG_ALIGN(length)
    return hdrSize + dataSize
}

/// Get first control message header from msghdr.
@inline(__always)
internal func CMSG_FIRSTHDR(_ mhdr: UnsafeMutablePointer<msghdr>) -> UnsafeMutablePointer<cmsghdr>? {
    let minLen = _CMSG_ALIGN(MemoryLayout<cmsghdr>.size)
    guard Int(mhdr.pointee.msg_controllen) >= minLen, let control = mhdr.pointee.msg_control else {
        return nil
    }
    return control.bindMemory(to: cmsghdr.self, capacity: 1)
}

/// Get next control message header.
///
/// POSIX Issue 8 (Austin Group Defect 978/1056) semantics:
/// - If `cmsg` is NULL, behave like `CMSG_FIRSTHDR`.
/// - The returned pointer is suitably aligned for `cmsghdr`.
/// - The next header must fit entirely within the ancillary data buffer,
///   including the payload length declared in its `cmsg_len` field.
@inline(__always)
internal func CMSG_NXTHDR(
    _ mhdr: UnsafeMutablePointer<msghdr>, _ cmsg: UnsafeMutablePointer<cmsghdr>?
) -> UnsafeMutablePointer<cmsghdr>? {
    // NULL cmsg -> equivalent to CMSG_FIRSTHDR
    guard let cmsg = cmsg else {
        return CMSG_FIRSTHDR(mhdr)
    }

    let hdrAlignedSize = _CMSG_ALIGN(MemoryLayout<cmsghdr>.size)
    let curAlignedLen = _CMSG_ALIGN(Int(cmsg.pointee.cmsg_len))

    // Defensive: cmsg_len must be at least the aligned header size
    guard curAlignedLen >= hdrAlignedSize else { return nil }

    // Advance to the next header start, then align the pointer itself
    let nextRaw = UnsafeMutableRawPointer(cmsg).advanced(by: curAlignedLen)
    let nextAligned = alignPointerUp(nextRaw, to: hdrAlignedSize)

    guard let control = mhdr.pointee.msg_control else { return nil }
    let bufferEnd = UnsafeMutableRawPointer(control).advanced(by: Int(mhdr.pointee.msg_controllen))

    // Must have room for at least one full cmsghdr
    guard nextAligned.advanced(by: hdrAlignedSize) <= bufferEnd else { return nil }

    let nextHdr = nextAligned.bindMemory(to: cmsghdr.self, capacity: 1)
    let nextTotalLen = _CMSG_ALIGN(Int(nextHdr.pointee.cmsg_len))

    // The next header's declared length must be valid and fit entirely in the buffer
    guard nextTotalLen >= hdrAlignedSize,
        nextAligned.advanced(by: nextTotalLen) <= bufferEnd
    else { return nil }

    return nextHdr
}

/// Align pointer up to the given alignment boundary.
@inline(__always)
private func alignPointerUp(_ ptr: UnsafeMutableRawPointer, to alignment: Int)
    -> UnsafeMutableRawPointer {
    let addr = Int(bitPattern: ptr)
    let aligned = (addr + alignment - 1) & ~(alignment - 1)
    return UnsafeMutableRawPointer(bitPattern: aligned)!
}

/// Get data pointer from control message header.
@inline(__always)
internal func CMSG_DATA(_ cmsg: UnsafeMutablePointer<cmsghdr>) -> UnsafeMutableRawPointer {
    // Data starts after the aligned cmsghdr structure
    return UnsafeMutableRawPointer(cmsg).advanced(by: _CMSG_ALIGN(MemoryLayout<cmsghdr>.size))
}

/// Const version for reading.
@inline(__always)
internal func CMSG_DATA_CONST(_ cmsg: UnsafePointer<cmsghdr>) -> UnsafeRawPointer {
    // Data starts after the aligned cmsghdr structure
    return UnsafeRawPointer(cmsg).advanced(by: _CMSG_ALIGN(MemoryLayout<cmsghdr>.size))
}

// MARK: - IPv4/IPv6 ancillary data parsing helpers

extension SocketControlMessage {
    /// Parse `IP_RECVIF` ancillary data (returns `sockaddr_dl` with interface index in `sdl_index`).
    public var ipv4RecvInterfaceIndex: UInt32? {
        guard level == IPPROTO_IP, type == IP_RECVIF, data.count >= MemoryLayout<sockaddr_dl>.size
        else { return nil }
        return data.withUnsafeBytes { bytes -> UInt32? in
            guard let base = bytes.baseAddress else { return nil }
            let sdl = base.assumingMemoryBound(to: sockaddr_dl.self)
            return UInt32(sdl.pointee.sdl_index)
        }
    }

    /// Parse `IP_PKTINFO` ancillary data (returns `in_pktinfo` with destination address and interface index).
    public var ipv4PacketInfo: (address: in_addr, interfaceIndex: UInt32)? {
        guard level == IPPROTO_IP, type == IP_PKTINFO, data.count >= MemoryLayout<in_pktinfo>.size
        else { return nil }
        return data.withUnsafeBytes { bytes -> (address: in_addr, interfaceIndex: UInt32)? in
            guard let base = bytes.baseAddress else { return nil }
            let pktinfo = base.assumingMemoryBound(to: in_pktinfo.self)
            return (pktinfo.pointee.ipi_addr, pktinfo.pointee.ipi_ifindex)
        }
    }

    /// Parse `IPV6_PKTINFO` ancillary data.
    public var ipv6PacketInfo: (address: in6_addr, interfaceIndex: UInt32)? {
        guard level == IPPROTO_IPV6, type == 46 /* IPV6_PKTINFO */,
            data.count >= MemoryLayout<in6_pktinfo>.size
        else { return nil }
        return data.withUnsafeBytes { bytes -> (address: in6_addr, interfaceIndex: UInt32)? in
            guard let base = bytes.baseAddress else { return nil }
            let pktinfo = base.assumingMemoryBound(to: in6_pktinfo.self)
            return (pktinfo.pointee.ipi6_addr, pktinfo.pointee.ipi6_ifindex)
        }
    }
}

// MARK: - Ancillary serialization helpers (internal)

internal func controlSpace(for messages: [SocketControlMessage]) -> Int {
    messages.reduce(0) { $0 + CMSG_SPACE($1.data.count) }
}

internal func serialize(
    controlMessages: [SocketControlMessage], into buffer: UnsafeMutableRawBufferPointer,
    msghdr: inout msghdr
) {
    msghdr.msg_control = buffer.baseAddress

    msghdr.msg_controllen = socklen_t(buffer.count)

    var current = CMSG_FIRSTHDR(&msghdr)
    var totalWritten = 0

    for msg in controlMessages {
        guard let cmsg = current else { break }
        cmsg.pointee.cmsg_level = msg.level
        cmsg.pointee.cmsg_type = msg.type
        let len = Int(CMSG_LEN(msg.data.count))
        cmsg.pointee.cmsg_len = socklen_t(len)

        totalWritten += len

        msg.data.withUnsafeBytes { src in
            guard let base = src.baseAddress else { return }
            memcpy(CMSG_DATA(cmsg), base, msg.data.count)
        }

        current = CMSG_NXTHDR(&msghdr, cmsg)
    }
}

internal func parse(controlMessagesFrom msghdr: UnsafePointer<msghdr>) -> [SocketControlMessage] {
    var result: [SocketControlMessage] = []
    var mutableMsghdr = msghdr.pointee
    var cursor = CMSG_FIRSTHDR(&mutableMsghdr)

    let rawHeaderSize = MemoryLayout<cmsghdr>.size

    while let cmsg = cursor {
        let header = cmsg.pointee
        let dataLen = Int(header.cmsg_len) - rawHeaderSize  // FIX: Subtract the size of the head real size.

        if dataLen > 0 {
            let data = Data(bytes: CMSG_DATA_CONST(cmsg), count: dataLen)
            result.append(
                SocketControlMessage(level: header.cmsg_level, type: header.cmsg_type, data: data)
            )
        }
        cursor = CMSG_NXTHDR(&mutableMsghdr, cmsg)
    }
    return result
}
