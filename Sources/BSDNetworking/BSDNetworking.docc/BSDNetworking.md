# ``BSDNetworking``

A low-level socket wrapper for macOS.

## Overview

This package offers network programming primitives useful in the creation of infrastructure tools like DHCP, TFTP, or mDNS.

`BSDNetworking` provides a direct, memory-safe Swift interface to Darwin's BSD sockets, including:
- **UDP Broadcast**: Essential for DHCP discovery.
- **Ancillary Data (`IP_RECVIF`, `IP_PKTINFO`)**: Extract the exact physical interface index and destination IP of an incoming packet.
- **Interface Binding**: Force outgoing packets through a specific network interface using `sendmsg`.
- **Strict Concurrency**: Built from the ground up to be Swift 6 compliant.

@Image(source: "arch.png", alt: "Arch of this framework", width: 500)

### Quick Start

Here is how you can listen to a UDP DHCP broadcast on port 67:

```swift
import Darwin
import BSDNetworking

let sock = try Socket(domain: .inet, type: .dgram)
try sock.enableBroadcast()
try sock.enableIPv4PacketInfo()
try sock.enableIPv4RecvIf()

let addr = SocketAddress(ipv4String: "0.0.0.0", port: 67)!
try sock.bind(to: addr)

while true {
    let msg = try sock.recvmsg()
    if let ifIndex = msg.controlMessages.first(where: { $0.type == IP_RECVIF })?.ipv4RecvInterfaceIndex {
        print("Received packet on interface: \(ifIndex)")
    }
}
```

## Topics

### Core Networking

- ``Socket``
- ``UDPServer``
- ``SocketAddress``

### Ancillary Data & Control Messages

- ``SocketMessage``
- ``SocketControlMessage``

### Socket Options

- ``SocketOptionLevel``
- ``SocketOptionName``

## Example

@Image(source: "example.png", alt: "Example", width: 500)
