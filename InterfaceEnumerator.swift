        for addr in iface.addresses where addr.address.ss_family == UInt8(AF_INET) {
            return withUnsafePointer(to: addr.address) { ptr in
                ptr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { ptr in
                    ptr.pointee.sin_addr
                }
            }
        }
