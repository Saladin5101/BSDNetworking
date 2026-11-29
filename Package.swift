// swift-tools-version: 6.0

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
import PackageDescription

let package = Package(
    name: "BSDNetworking",
    platforms: [
        .macOS(.v10_15),
        .iOS(.v13),
        .tvOS(.v13),
        .watchOS(.v6),
        .visionOS(.v1)
    ],
    products: [
        .library(
            name: "BSDNetworking",
            targets: ["BSDNetworking"]
        ),
    ],
    targets: [
        .target(
            name: "BSDNetworking",
            dependencies: [],
            path: "Sources/BSDNetworking"
        ),
        .testTarget(
            name: "BSDNetworkingTests",
            dependencies: ["BSDNetworking"],
            path: "Tests/BSDNetworkingTests"
        ),
    ]
)
