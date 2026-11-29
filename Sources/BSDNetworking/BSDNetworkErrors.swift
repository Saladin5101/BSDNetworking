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

/// Errors raised by the BSDNetworking layer. Each case preserves the raw BSD `errno`
/// so the caller can diagnose failures exactly as they would in C.
public enum BSDNetworkError: Error, Equatable, Sendable {
    case socketCreationFailed(domain: Int32, type: Int32, protocol: Int32, errno: Int32)
    case optionFailed(level: Int32, option: Int32, errno: Int32)
    case bindFailed(errno: Int32)
    case connectFailed(errno: Int32)
    case listenFailed(errno: Int32)
    case acceptFailed(errno: Int32)
    case sendFailed(errno: Int32)
    case receiveFailed(errno: Int32)
    case fcntlFailed(errno: Int32)
    case interfaceNotFound(index: UInt32)
    case invalidAddress
    case socketClosed
    case unsupportedAddressFamily(Int32)
}
