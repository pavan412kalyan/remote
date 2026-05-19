import Foundation
import Network
import Darwin

struct LocalNetworkDiscoveryService: DeviceDiscoveryService {
    private let adbPort = 5555
    private let batchSize = 8

    func discoverDevices() async throws -> [FireTVDevice] {
        let localAddresses = LocalIPv4AddressReader.localAddresses()
        RemoteLogger.info("Discovery local IPv4 addresses: \(localAddresses.joined(separator: ", "))")
        var subnets = IPv4Subnet.uniqueSubnets(from: localAddresses)
        if subnets.isEmpty {
            RemoteLogger.info("Discovery using common home subnet fallback")
            subnets = IPv4Subnet.commonHomeSubnets
        }
        guard !subnets.isEmpty else {
            return []
        }

        return await withTaskGroup(of: [FireTVDevice].self) { group in
            for subnet in subnets {
                group.addTask {
                    await discoverByPortProbe(subnet: subnet)
                }
            }

            var devicesByHost: [String: FireTVDevice] = [:]
            for await devices in group {
                for device in devices {
                    RemoteLogger.info("Discovery candidate \(device.host):\(device.port) \(device.model)")
                    let existing = devicesByHost[device.host]
                    if existing == nil || device.port == 5555 {
                        devicesByHost[device.host] = device
                    }
                }
            }

            return devicesByHost.values.sorted { $0.host.localizedStandardCompare($1.host) == .orderedAscending }
        }
    }

    private func discoverByPortProbe(subnet: IPv4Subnet) async -> [FireTVDevice] {
        RemoteLogger.info("Discovery scanning subnet \(subnet.prefix).x on ADB port \(adbPort)")
        return await probe(hosts: subnet.hosts, port: adbPort, timeout: 0.25)
    }

    private func probe(hosts: [String], port: Int, timeout: TimeInterval) async -> [FireTVDevice] {
        var devices: [FireTVDevice] = []
        let targets = hosts.map { (host: $0, port: port) }

        for batchStart in stride(from: 0, to: targets.count, by: batchSize) {
            let batchEnd = min(batchStart + batchSize, targets.count)
            let batch = targets[batchStart..<batchEnd]
            RemoteLogger.debug("Port probe batch \(batchStart)-\(batchEnd - 1) port \(port)")

            await withTaskGroup(of: FireTVDevice?.self) { group in
                for target in batch {
                    group.addTask {
                        let isOpen = await TCPPortProbe.canConnect(host: target.host, port: target.port, timeout: timeout)
                        guard isOpen else { return nil }
                        RemoteLogger.info("Port open \(target.host):\(target.port)")
                        return FireTVDevice(
                            name: "Fire TV at \(target.host)",
                            host: target.host,
                            port: target.port,
                            model: self.modelName(for: target.port),
                            supportsPairing: false
                        )
                    }
                }

                for await device in group {
                    guard let device else { continue }
                    devices.append(device)
                }
            }
        }

        return devices
    }

    private func modelName(for port: Int) -> String {
        switch port {
        case 5555: "ADB-enabled Fire TV"
        default: "Fire TV"
        }
    }
}

struct LocalADBPortTestService: ADBPortTestService {
    func testADBPort(host: String, port: Int) async -> Bool {
        RemoteLogger.info("Manual port test start \(host):\(port)")
        return await TCPPortProbe.canConnect(host: host, port: port, timeout: 1.5)
    }
}

private enum TCPPortProbe {
    static func canConnect(host: String, port: Int, timeout: TimeInterval) async -> Bool {
        await withCheckedContinuation { continuation in
            let queue = DispatchQueue(label: "firetv.port-probe.\(host).\(port)")
            let connection = NWConnection(
                host: NWEndpoint.Host(host),
                port: NWEndpoint.Port(rawValue: UInt16(port)) ?? 5555,
                using: .tcp
            )
            var didResume = false

            func finish(_ value: Bool) {
                guard !didResume else { return }
                didResume = true
                connection.cancel()
                continuation.resume(returning: value)
            }

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    queue.async { finish(true) }
                case .failed, .cancelled:
                    queue.async { finish(false) }
                default:
                    break
                }
            }

            queue.asyncAfter(deadline: .now() + timeout) {
                finish(false)
            }
            connection.start(queue: queue)
        }
    }
}

private enum LocalIPv4AddressReader {
    static func localAddresses() -> [String] {
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let first = interfaces else { return [] }
        defer { freeifaddrs(interfaces) }

        var wifiAddresses: [String] = []
        var fallbackAddresses: [String] = []
        var pointer: UnsafeMutablePointer<ifaddrs>? = first

        while pointer != nil {
            guard let interface = pointer?.pointee,
                  let addressPointer = interface.ifa_addr else {
                pointer = pointer?.pointee.ifa_next
                continue
            }

            let name = String(cString: interface.ifa_name)
            let family = addressPointer.pointee.sa_family
            let flags = Int32(interface.ifa_flags)
            let isUp = (flags & IFF_UP) == IFF_UP
            let isLoopback = (flags & IFF_LOOPBACK) == IFF_LOOPBACK

            if family == UInt8(AF_INET), isUp, !isLoopback {
                var socketAddress = addressPointer.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
                var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                guard inet_ntop(AF_INET, &socketAddress.sin_addr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil else {
                    pointer = interface.ifa_next
                    continue
                }

                let ipAddress = String(cString: buffer)
                if name == "en0" {
                    wifiAddresses.append(ipAddress)
                } else {
                    fallbackAddresses.append(ipAddress)
                }
            }

            pointer = interface.ifa_next
        }

        let addresses = wifiAddresses + fallbackAddresses
        return Array(NSOrderedSet(array: addresses)) as? [String] ?? addresses
    }
}

private struct IPv4Subnet {
    let prefix: String
    let hosts: [String]

    static let commonHomeSubnets = [
        IPv4Subnet(prefix: "192.168.1"),
        IPv4Subnet(prefix: "192.168.0"),
        IPv4Subnet(prefix: "10.0.0"),
        IPv4Subnet(prefix: "10.0.1")
    ]

    init?(address: String) {
        let parts = address.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4, Self.isLikelyLAN(parts) else { return nil }
        let prefix = "\(parts[0]).\(parts[1]).\(parts[2])"
        self.prefix = prefix
        hosts = Self.prioritizedHostNumbers
            .map { "\(prefix).\($0)" }
            .filter { $0 != address }
    }

    private init(prefix: String) {
        self.prefix = prefix
        hosts = Self.prioritizedHostNumbers.map { "\(prefix).\($0)" }
    }

    static func uniqueSubnets(from addresses: [String]) -> [IPv4Subnet] {
        var seenPrefixes = Set<String>()
        var result: [IPv4Subnet] = []
        for address in addresses {
            guard let subnet = IPv4Subnet(address: address),
                  !seenPrefixes.contains(subnet.prefix) else {
                continue
            }
            seenPrefixes.insert(subnet.prefix)
            result.append(subnet)
        }
        return result
    }

    private static var prioritizedHostNumbers: [Int] {
        let early = [1, 2, 3, 4, 5, 10, 20, 50, 100, 101, 150, 200, 201, 240, 241, 242, 243, 244, 245, 246, 247, 248, 249, 250, 251, 252, 253, 254]
        let remaining = (1...254).filter { !early.contains($0) }
        return early + remaining
    }

    private static func isLikelyLAN(_ parts: [Int]) -> Bool {
        if parts[0] == 10 { return true }
        if parts[0] == 172 && (16...31).contains(parts[1]) { return true }
        if parts[0] == 192 && parts[1] == 168 { return true }
        return false
    }
}
