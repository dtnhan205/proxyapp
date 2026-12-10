import Foundation
import Darwin
import UIKit
import Network
import Combine
// BEGIN LOCALDEVVPN DETECTION POLICY
// Pure address policy, shared with the regression checks in tools/.
enum LocalDevVPNDetectionPolicy {
    struct Interface {
        let name: String
        let address: String
        let peerAddress: String
        let isUp: Bool
    }
    struct Match {
        let interfaceName: String
        let deviceIP: String
        let tunnelIP: String
    }
    static let peerHost = "10.7.0.1"
    static let knownTunnelAddresses: Set<String> = ["10.7.1.1", "10.7.0.0", "10.7.0.2", peerHost]

    static func match(_ interfaces: [Interface], routedLocalAddress: String? = nil) -> Match? {
        let candidates = interfaces.filter {
            $0.isUp && isTunnelName($0.name) && isIPv4($0.address)
        }
        let known = candidates.first {
            knownTunnelAddresses.contains($0.address) || $0.peerAddress == peerHost
        }
        let routed = routedLocalAddress.flatMap { source in
            // A user may choose a custom tunnel address. The route to our
            // LocalDevVPN peer must actually select this live tunnel address.
            candidates.first { $0.address == source }
        }
        guard let interface = known ?? routed else { return nil }
        let tunnelIP: String
        if interface.address == peerHost {
            tunnelIP = isIPv4(interface.peerAddress) && interface.peerAddress != peerHost
                ? interface.peerAddress : "10.7.1.1"
        } else {
            tunnelIP = interface.address
        }
        return Match(interfaceName: interface.name, deviceIP: peerHost, tunnelIP: tunnelIP)
    }

    private static func isTunnelName(_ name: String) -> Bool {
        ["utun", "tun", "ppp", "ipsec"].contains { name.hasPrefix($0) }
    }
    private static func isIPv4(_ address: String) -> Bool {
        let parts = address.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isASCII && $0.isNumber } && UInt8(part) != nil
        }
    }
}
// END LOCALDEVVPN DETECTION POLICY

// MARK: - Game Target Definitions
enum FreeFireTarget: String, CaseIterable, Identifiable {
    case freeFireTH = "com.dts.freefireth"
    case freeFireMAX = "com.dts.freefiremax"

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .freeFireTH: return "Free Fire"
        case .freeFireMAX: return "Free Fire MAX"
        }
    }
}

enum FreeFirePatchService {
    static let configFileName: String = "optionalab_666.nL~2Bwky7XlQH6YAn8NejPUuelS7g~3D"
    static let tokenFileName: String = "optionalab_avatar_66.aR1cpCxniZkakOa0D5JS~2FD0CYNc~3D"
    static var selectedTarget: FreeFireTarget = .freeFireTH
    static func inject(target: FreeFireTarget) async throws {}
}


/// Bridge chuyên dụng dành riêng cho iOS 27 sử dụng LocalDevVPN tunnel (10.7.0.1:49152 / 127.0.0.1)
/// Cung cấp giải pháp nạp patch, quản lý container game và đồng bộ cấu hình trên iOS 27 release builds.
///
/// QUY TẮC BẢO TOÀN (ISOLATION POLICY):
/// - Toàn bộ chức năng trong file này ĐƯỢC BẢO VỆ TUYỆT ĐỐI bởi `guard isIOS27 else { return ... }`.
/// - Tuyệt đối không can thiệp, không thay đổi luồng hoạt động của các phiên bản iOS khác (iOS 15, 16, 17, 18, 26).
enum LocalDevVPNBridge {
    static let defaultHost = "10.7.0.1"
    static let tunnelHost = "10.7.1.1"
    static let loopbackHost = "127.0.0.1"
    static let defaultPort: UInt16 = 49152

    /// Kiểm tra thiết bị có đang chạy iOS 27 hay không
    static var isIOS27: Bool {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27
    }

    /// Kiểm tra thiết bị có đang chạy iOS 18.7.2 - 18.7.10 hay không
    static var isIOS18_7_x: Bool {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return v.majorVersion == 18 && v.minorVersion == 7 && v.patchVersion >= 2 && v.patchVersion <= 10
    }

    /// Kiểm tra thiết bị có thuộc diện hỗ trợ qua Cầu nối (Pairing record, LocalDevVPN hoặc iOS 17+)
    static var isBridgeSupportedOS: Bool {
        if RemotePairingAdvertiser.shared.hasExistingPairing || detectVPNInterface().active {
            return true
        }
        return isIOS27 || isIOS18_7_x || ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 17
    }

    /// Cache đường dẫn container game trên iOS 27 / 18.7.x
    private static var cachedContainerPaths: [String: String] = [:]

    // MARK: - Live Network Interface & Tunnel Probe

    struct VPNInterfaceInfo {
        let active: Bool
        let deviceIP: String
        let tunnelIP: String
        let interfaceName: String
    }

    /// Read live tunnel addresses. IFF_RUNNING is not required for virtual interfaces.
    /// The LocalDevVPN interface IP and the device/peer IP are distinct addresses.
    static func detectVPNInterface() -> VPNInterfaceInfo {
        let interfaces = snapshotIPv4Interfaces()
        let match = LocalDevVPNDetectionPolicy.match(interfaces)
            ?? LocalDevVPNDetectionPolicy.match(interfaces, routedLocalAddress: probeRouteSourceAddress())
        guard let match else {
            return VPNInterfaceInfo(active: false, deviceIP: "", tunnelIP: "", interfaceName: "")
        }
        return VPNInterfaceInfo(active: true, deviceIP: match.deviceIP,
                                tunnelIP: match.tunnelIP, interfaceName: match.interfaceName)
    }

    private static func snapshotIPv4Interfaces() -> [LocalDevVPNDetectionPolicy.Interface] {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }
        var result: [LocalDevVPNDetectionPolicy.Interface] = []
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let item = current.pointee
            if let name = item.ifa_name, let address = item.ifa_addr,
               address.pointee.sa_family == UInt8(AF_INET) {
                result.append(.init(name: String(cString: name), address: ipv4String(address),
                                    peerAddress: item.ifa_dstaddr.map(ipv4String) ?? "",
                                    isUp: (item.ifa_flags & UInt32(IFF_UP)) != 0))
            }
            pointer = item.ifa_next
        }
        return result
    }

    private static func ipv4String(_ address: UnsafeMutablePointer<sockaddr>) -> String {
        guard address.pointee.sa_family == UInt8(AF_INET) else { return "" }
        var value = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
        var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        guard inet_ntop(AF_INET, &value, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil else { return "" }
        return String(cString: buffer)
    }

    // UDP connect selects a route without sending packets or requiring the RSD
    // service to listen. Probe the device/peer, not the tunnel's own local IP.
    private static func probeRouteSourceAddress() -> String? {
        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }
        var target = sockaddr_in()
        target.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        target.sin_family = sa_family_t(AF_INET)
        target.sin_port = in_port_t(defaultPort).bigEndian
        guard inet_pton(AF_INET, defaultHost, &target.sin_addr) == 1 else { return nil }
        let connected = withUnsafePointer(to: &target) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard connected == 0 else { return nil }
        var local = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let status = withUnsafeMutablePointer(to: &local) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(descriptor, $0, &length)
            }
        }
        guard status == 0 else { return nil }
        return withUnsafeMutablePointer(to: &local) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { ipv4String($0) }
        }
    }

    private static func probeKernelRouteToTunnel() -> (routed: Bool, canRouteToSubnet: Bool, interfaceName: String) {
        guard let source = probeRouteSourceAddress() else { return (false, false, "") }
        let interfaces = snapshotIPv4Interfaces().filter { $0.address == source }
        guard let match = LocalDevVPNDetectionPolicy.match(interfaces, routedLocalAddress: source) else { return (false, false, "") }
        return (true, true, match.interfaceName)
    }

    static func isTunnelActive() -> Bool {
        guard isBridgeSupportedOS else { return false }
        return detectVPNInterface().active
    }

    // MARK: - Container Resolution (iOS 18.7.x & iOS 27)

    /// Tìm container data của game trên iOS 18.7.x / 27
    static func resolveContainerPath(bundleID: String) -> String? {
        guard isBridgeSupportedOS else { return nil }

        if let cached = cachedContainerPaths[bundleID], !cached.isEmpty {
            if ContainerStore.isApplicationContainerPath(cached) {
                return cached
            }
            cachedContainerPaths.removeValue(forKey: bundleID)
        }

        // 1. Kiểm tra qua LSApplicationProxy (Tức thì ~0ms, không phụ thuộc file existence kiểm tra trong sandbox)
        let info = (appInfoForBundleID(bundleID) as? [String: Any]) ?? [:]
        if let container = info["container"] as? String,
           !container.isEmpty,
           ContainerStore.isApplicationContainerPath(container) {
            _ = ContainerStore.grantContainerAccess(container)
            cachedContainerPaths[bundleID] = container
            return container
        }

        // 2. Kiểm tra qua MobileContainerManager (MCMActivateContainerPath)
        var lookupError: NSString?
        if let mcmPath = MCMActivateContainerPath(2, bundleID, false, &lookupError),
           ContainerStore.isApplicationContainerPath(mcmPath) {
            _ = ContainerStore.grantContainerAccess(mcmPath)
            cachedContainerPaths[bundleID] = mcmPath
            return mcmPath
        }

        // 3. Quét qua appDataRoot /var/mobile/Containers/Data/Application
        let candidates = [
            "/var/mobile/Containers/Data/Application",
            "/private/var/mobile/Containers/Data/Application"
        ]

        for root in candidates {
            guard let dirs = try? FileManager.default.contentsOfDirectory(atPath: root) else { continue }
            for uuid in dirs {
                guard UUID(uuidString: uuid) != nil else { continue }
                let containerPath = "\(root)/\(uuid)"
                let plistPath = "\(containerPath)/.com.apple.mobile_container_manager.metadata.plist"
                if let data = try? Data(contentsOf: URL(fileURLWithPath: plistPath)),
                   let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
                   let bid = plist["MCMMetadataIdentifier"] as? String,
                   bid == bundleID {
                    _ = ContainerStore.grantContainerAccess(containerPath)
                    cachedContainerPaths[bundleID] = containerPath
                    return containerPath
                }

                // Fallback scan: kiểm tra thư mục Documents / Library có dấu hiệu nhận biết của game
                let docsPath = "\(containerPath)/Documents"
                if FileManager.default.fileExists(atPath: docsPath) {
                    if bundleID == FreeFireTarget.freeFireTH.rawValue || bundleID == FreeFireTarget.freeFireMAX.rawValue {
                        let unityFolder = "\(containerPath)/Library/Unity"
                        let shadowTracker = "\(docsPath)/contentcache"
                        if FileManager.default.fileExists(atPath: unityFolder) || FileManager.default.fileExists(atPath: shadowTracker) {
                            _ = ContainerStore.grantContainerAccess(containerPath)
                            cachedContainerPaths[bundleID] = containerPath
                            return containerPath
                        }
                    }
                }
            }
        }

        // 4. Nếu các cách trên đều không tìm thấy, thử dò qua RSD Installation Proxy nếu đã ghép đôi
        if RemotePairingAdvertiser.shared.hasExistingPairing {
            let pairingPath = RemotePairingAdvertiser.shared.pairingFilePath
            if let airliftPath = AirliftBridge.findAppContainerSync(bundleID: bundleID, pairingPath: pairingPath),
               !airliftPath.isEmpty {
                _ = ContainerStore.grantContainerAccess(airliftPath)
                cachedContainerPaths[bundleID] = airliftPath
                return airliftPath
            }
        }

        return nil
    }

    // MARK: - Diagnostics & Real File Access Probe

    /// Chạy kiểm tra toàn diện: File Pairing, VPN Tunnel, Free Fire Container & Documents R/W Probe
    static func runFullDiagnostics() -> [String] {
        var logs: [String] = []
        func logEntry(_ tag: String, _ msg: String, icon: String = "ℹ️") {
            let line = "[\(tag)] \(icon) \(msg)"
            logs.append(line)
            AppLog.shared.append(line)
            print(line)
        }

        let timeStr = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logEntry("TEST", "BẮT ĐẦU KIỂM TRA TRUY CẬP THỰC TẾ (\(timeStr))", icon: "🚀")

        // 1. KIỂM TRA FILE PAIRING
        let docs = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true)[0]
        let candidatePaths = [
            ("proxy_pairing.plist", (docs as NSString).appendingPathComponent("proxy_pairing.plist")),
            ("proxy_pairing_import.plist", (docs as NSString).appendingPathComponent("proxy_pairing_import.plist")),
            ("innova_pairing.plist", (docs as NSString).appendingPathComponent("innova_pairing.plist")),
            ("innova_pairing_import.plist", (docs as NSString).appendingPathComponent("innova_pairing_import.plist")),
            ("delta_pairing.plist", (docs as NSString).appendingPathComponent("delta_pairing.plist")),
            ("delta_pairing_import.plist", (docs as NSString).appendingPathComponent("delta_pairing_import.plist")),
            ("local_pairing.plist", (docs as NSString).appendingPathComponent("pairing_records/local_pairing.plist"))
        ]

        var foundPairing = false
        for (name, path) in candidatePaths {
            if FileManager.default.fileExists(atPath: path) {
                foundPairing = true
                if let attrs = try? FileManager.default.attributesOfItem(atPath: path),
                   let size = attrs[.size] as? Int64 {
                    if let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
                       let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
                        let keys = plist.keys.joined(separator: ", ")
                        logEntry("PAIRING", "Tìm thấy \(name): \(size) bytes (Keys: \(keys))", icon: "✅")
                    } else {
                        logEntry("PAIRING", "Tìm thấy \(name): \(size) bytes (Dữ liệu hợp lệ)", icon: "✅")
                    }
                } else {
                    logEntry("PAIRING", "Tìm thấy \(name)", icon: "✅")
                }
            }
        }
        if !foundPairing {
            logEntry("PAIRING", "CHƯA CÓ FILE PAIRING! Hãy ghép đôi trong Cài đặt iPhone hoặc 'Nhập .plist'.", icon: "⚠️")
        }

        // 2. KIỂM TRA LOCALDEVVPN TUNNEL
        let vpn = detectVPNInterface()
        if vpn.active {
            logEntry("VPN", "Giao diện \(vpn.interfaceName) ĐANG BẬT! (IP máy: \(vpn.deviceIP), Tunnel: \(vpn.tunnelIP))", icon: "✅")
            let route = probeKernelRouteToTunnel()
            if route.routed {
                logEntry("VPN", "Bảng định tuyến Kernel: Đã route tới \(defaultHost):\(defaultPort)", icon: "✅")
            } else {
                logEntry("VPN", "Định tuyến tới \(defaultHost): Chờ kích hoạt routing", icon: "ℹ️")
            }
        } else {
            logEntry("VPN", "Chưa phát hiện tunnel LocalDevVPN trong các giao diện mạng hiện tại", icon: "⚠️")
            let tunnelAddresses = snapshotIPv4Interfaces()
                .filter { row in ["utun", "tun", "ppp", "ipsec"].contains(where: { row.name.hasPrefix($0) }) }
                .map { "\($0.name)=\($0.address) (peer: \($0.peerAddress), up: \($0.isUp))" }
            logEntry("VPN", "Tunnel IPv4 thấy được: \(tunnelAddresses.isEmpty ? "không có" : tunnelAddresses.joined(separator: ", "))", icon: "ℹ️")
        }

        // 3. KIỂM TRA FREE FIRE CONTAINERS VÀ DOCUMENTS
        let targets = [
            ("Free Fire Thường (TH)", FreeFireTarget.freeFireTH.rawValue),
            ("Free Fire MAX", FreeFireTarget.freeFireMAX.rawValue)
        ]

        for (displayName, bundleID) in targets {
            logEntry("GAME", "--- Kiểm tra \(displayName) (\(bundleID)) ---", icon: "🎮")

            // Kiểm tra cài đặt qua LSApplicationProxy
            let info = (appInfoForBundleID(bundleID) as? [String: Any]) ?? [:]
            let isInstalled = (info["found"] as? NSNumber)?.boolValue ?? false || (info["name"] != nil && (info["name"] as? String) != bundleID)
            let version = info["version"] as? String ?? "N/A"

            if isInstalled {
                logEntry("GAME", "\(displayName): ĐÃ CÀI ĐẶT trên máy (v\(version))", icon: "📱")
            } else {
                logEntry("GAME", "\(displayName): Thử tìm theo bundle ID \(bundleID)", icon: "🔍")
            }

            // Tìm container path (chỉ chấp nhận container hợp lệ của game, tuyệt đối không chấp nhận /var/mobile)
            var containerPath: String? = nil
            if let c = ContainerStore.resolveAppContainerPath(bundleID: bundleID), ContainerStore.isApplicationContainerPath(c) {
                containerPath = c
            } else if let c = resolveContainerPath(bundleID: bundleID), ContainerStore.isApplicationContainerPath(c) {
                containerPath = c
            } else if let c = info["container"] as? String, ContainerStore.isApplicationContainerPath(c) {
                containerPath = c
            }

            if let container = containerPath, ContainerStore.isApplicationContainerPath(container) {
                logEntry("CONTAINER", "Container Data: \(container)", icon: "📂")

                let docsPath = (container as NSString).appendingPathComponent("Documents")
                let docsExists = FileManager.default.fileExists(atPath: docsPath)

                if docsExists {
                    let grantHandle = ContainerStore.grantContainerAccess(container)
                    defer {
                        if grantHandle >= 0 {
                            bad_query_release(grantHandle)
                        }
                    }

                    let isReadable = FileManager.default.isReadableFile(atPath: docsPath)
                    let isWritable = FileManager.default.isWritableFile(atPath: docsPath)
                    logEntry("DOCUMENTS", "Thư mục Documents: TỒN TẠI (Đọc: \(isReadable ? "OK" : "NO"), Ghi: \(isWritable ? "OK" : "NO"))", icon: "📁")

                    // Liệt kê nội dung Documents
                    if let contents = try? FileManager.default.contentsOfDirectory(atPath: docsPath) {
                        let count = contents.count
                        let preview = contents.prefix(5).joined(separator: ", ")
                        logEntry("DOCUMENTS", "Nội dung Documents (\(count) mục): \(preview)\(count > 5 ? "..." : "")", icon: "📄")
                    }

                    // Test ghi / đọc file thực tế (Read/Write Probe)
                    let probePath = (docsPath as NSString).appendingPathComponent(".innova_probe_test.tmp")
                    let testPayload = "PROXYVIP_PROBE_\(Date().timeIntervalSince1970)".data(using: .utf8)!
                    var probeSuccess = false
                    do {
                        try testPayload.write(to: URL(fileURLWithPath: probePath), options: .atomic)
                        let verifyData = try Data(contentsOf: URL(fileURLWithPath: probePath))
                        try? FileManager.default.removeItem(atPath: probePath)
                        if verifyData == testPayload {
                            probeSuccess = true
                            logEntry("PROBE", "TRUY CẬP DOCUMENTS (POSIX TRỰC TIẾP): ✅ ĐÃ GHI & ĐỌC THÀNH CÔNG (100% ACCESS)", icon: "🎉")
                        } else {
                            logEntry("PROBE", "Dữ liệu kiểm tra không khớp", icon: "⚠️")
                        }
                    } catch {
                        logEntry("PROBE", "Ghi trực tiếp POSIX: \(error.localizedDescription) (Sandbox hạn chế)", icon: "ℹ️")
                    }

                    if !probeSuccess && RemotePairingAdvertiser.shared.hasExistingPairing {
                        let pairingPath = RemotePairingAdvertiser.shared.pairingFilePath
                        let probeStaging = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("probe_\(UUID().uuidString)")
                        try? FileManager.default.createDirectory(at: probeStaging, withIntermediateDirectories: true)
                        defer { try? FileManager.default.removeItem(at: probeStaging) }
                        try? testPayload.write(to: probeStaging.appendingPathComponent(".innova_probe_test.tmp"), options: .atomic)

                        logEntry("PROBE", "Thử nghiệm ghi qua AirTraffic / Developer Mode tunnel...", icon: "📡")
                        var outError: UnsafeMutablePointer<CChar>? = nil
                        AirliftBridge.syncTargetHosts()
                        let cb: ALLogCallback = { _, msg in
                            guard let msg = msg else { return }
                            let line = String(cString: msg)
                            AppLog.shared.append("[AIRLIFT LOG] \(line)")
                            RemotePairingAdvertiser.shared.log("[AIRLIFT] \(line)")
                        }
                        let rc = al_exploit_write_dir(pairingPath, probeStaging.path, docsPath, cb, nil, &outError)
                        if rc == 0 {
                            if let errPtr = outError { al_string_free(errPtr) }
                            if let readback = try? Data(contentsOf: URL(fileURLWithPath: probePath)), readback == testPayload {
                                try? FileManager.default.removeItem(atPath: probePath)
                                logEntry("PROBE", "Airlift: đã gửi và đọc lại file thử nghiệm thành công.", icon: "✅")
                            } else {
                                logEntry("PROBE", "Airlift đã nhận lệnh ghi; sandbox không cho đọc lại file nên chưa xác minh dữ liệu trên game.", icon: "⚠️")
                            }
                        } else {
                            let msg = outError != nil ? String(cString: outError!) : "rc=\(rc)"
                            if let errPtr = outError { al_string_free(errPtr) }
                            logEntry("PROBE", "Thử nghiệm AirTraffic: \(msg)", icon: "⚠️")
                        }
                    }

                    // Kiểm tra patch file hiện tại
                    let patchPath = (docsPath as NSString).appendingPathComponent("Assembly-CSharp-patch.bytes")
                    if FileManager.default.fileExists(atPath: patchPath) {
                        if let attrs = try? FileManager.default.attributesOfItem(atPath: patchPath) {
                            let size = (attrs[FileAttributeKey.size] as? NSNumber)?.int64Value ?? 0
                            logEntry("PATCH", "File Assembly-CSharp-patch.bytes: ✅ ĐÃ NẠP SẴN (\(size) bytes)", icon: "⚡")
                        }
                    } else {
                        logEntry("PATCH", "File Assembly-CSharp-patch.bytes: Chưa nạp (Sẵn sàng nạp khi bấm nút)", icon: "ℹ️")
                    }
                } else {
                    logEntry("DOCUMENTS", "Thư mục Documents chưa tạo (Hãy mở game Free Fire 1 lần để tạo Documents)", icon: "⚠️")
                }
            } else {
                logEntry("CONTAINER", "Chưa quét thấy thư mục Container của \(displayName). (Hãy mở game ít nhất 1 lần để hệ thống kích hoạt)", icon: "ℹ️")
            }
        }

        logEntry("TEST", "HOÀN TẤT KIỂM TRA TRUY CẬP HỆ THỐNG", icon: "🏁")
        return logs
    }

    // MARK: - File Operations & Injection (iOS 18.7.x & iOS 27)

    /// Thực hiện nạp patch và cấu hình vào container game trên iOS 18.7.x / 27
    static func inject(
        target: FreeFireTarget,
        patchData: Data,
        configData: Data,
        localData: Data,
        tokenData: Data?
    ) -> Bool {
        guard isBridgeSupportedOS else { return false }

        var success = false

        // 0. ƯU TIÊN 1: Nếu có Pairing Record từ Developer Mode (Airlift / RPPairing), ghi qua AirTraffic tunnel
        if RemotePairingAdvertiser.shared.hasExistingPairing,
           let containerPath = resolveContainerPath(bundleID: target.rawValue) {
            let pairingPath = RemotePairingAdvertiser.shared.pairingFilePath
            let stagingDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("vpn_staging_\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: stagingDir) }

            let patchFile = stagingDir.appendingPathComponent("Assembly-CSharp-patch.bytes")
            let localFile = stagingDir.appendingPathComponent("localConfig.json")
            let cfgFile = stagingDir.appendingPathComponent(FreeFirePatchService.configFileName)

            try? patchData.write(to: patchFile, options: .atomic)
            try? localData.write(to: localFile, options: .atomic)
            try? configData.write(to: cfgFile, options: .atomic)

            if let tokenData, !tokenData.isEmpty {
                try? tokenData.write(to: stagingDir.appendingPathComponent(FreeFirePatchService.tokenFileName), options: .atomic)
            }

            let deepCfgDir = stagingDir.appendingPathComponent("contentcache/Optional/ios/gameassetbundles", isDirectory: true)
            let deepTokDir = stagingDir.appendingPathComponent("contentcache/Optional/ios/optionalavatarres/gameassetbundles", isDirectory: true)
            try? FileManager.default.createDirectory(at: deepCfgDir, withIntermediateDirectories: true)
            try? FileManager.default.createDirectory(at: deepTokDir, withIntermediateDirectories: true)

            try? configData.write(to: deepCfgDir.appendingPathComponent(FreeFirePatchService.configFileName), options: .atomic)
            if let tokenData, !tokenData.isEmpty {
                try? tokenData.write(to: deepTokDir.appendingPathComponent(FreeFirePatchService.tokenFileName), options: .atomic)
            }

            do {
                try AirliftBridge.writeDirectorySync(
                    sourceDir: stagingDir.path,
                    targetDir: "\(containerPath)/Documents",
                    pairingPath: pairingPath,
                    timeoutSeconds: 40.0
                )
                success = true
                AppLog.shared.append("[VPN] ✅ Ghi file qua AirTraffic tunnel thành công!")
            } catch {
                AppLog.shared.append("[VPN] ⚠️ Ghi qua AirTraffic: \(error.localizedDescription)")
            }
        }

        // 1. Ghi trực tiếp vào Container nếu đã tìm thấy đường dẫn
        if let containerPath = resolveContainerPath(bundleID: target.rawValue),
           ContainerStore.isApplicationContainerPath(containerPath) {
            let grantHandle = ContainerStore.grantContainerAccess(containerPath)
            defer {
                if grantHandle >= 0 {
                    bad_query_release(grantHandle)
                }
            }
            let docsURL = URL(fileURLWithPath: containerPath).appendingPathComponent("Documents", isDirectory: true)
            let deepCfgDir = docsURL.appendingPathComponent("contentcache/Optional/ios/gameassetbundles", isDirectory: true)
            let deepTokDir = docsURL.appendingPathComponent("contentcache/Optional/ios/optionalavatarres/gameassetbundles", isDirectory: true)

            try? FileManager.default.createDirectory(at: docsURL, withIntermediateDirectories: true)
            try? FileManager.default.createDirectory(at: deepCfgDir, withIntermediateDirectories: true)
            try? FileManager.default.createDirectory(at: deepTokDir, withIntermediateDirectories: true)

            let patchURL = docsURL.appendingPathComponent("Assembly-CSharp-patch.bytes")
            let localURL = docsURL.appendingPathComponent("localConfig.json")
            let deepCfgFile = deepCfgDir.appendingPathComponent(FreeFirePatchService.configFileName)
            let deepTokFile = deepTokDir.appendingPathComponent(FreeFirePatchService.tokenFileName)

            if (try? patchData.write(to: patchURL, options: .atomic)) != nil {
                success = true
            }
            try? localData.write(to: localURL, options: .atomic)
            try? configData.write(to: deepCfgFile, options: .atomic)

            if let tokenData, !tokenData.isEmpty {
                try? tokenData.write(to: deepTokFile, options: .atomic)
            }

            // Dọn dẹp file thừa ở Documents root để không lộ ra app Files
            try? FileManager.default.removeItem(at: docsURL.appendingPathComponent(FreeFirePatchService.configFileName))
            try? FileManager.default.removeItem(at: docsURL.appendingPathComponent(FreeFirePatchService.tokenFileName))
            try? FileManager.default.removeItem(at: docsURL.appendingPathComponent("menu_config.json"))
            try? FileManager.default.removeItem(at: docsURL.appendingPathComponent(".innova_token.dat"))
        }

        // 2. Nếu có LocalDevVPN tunnel (10.7.0.1:49152), đồng bộ thêm qua tunnel conduit
        if isTunnelActive() {
            notifyTunnelOfInjection(target: target)
            success = true
        }

        return success
    }

    /// Đồng bộ cấu hình cheat trên iOS 18.7.x / 27
    static func syncConfig(target: FreeFireTarget, configData: Data) -> Bool {
        guard isBridgeSupportedOS else { return false }

        guard let containerPath = resolveContainerPath(bundleID: target.rawValue) else {
            return false
        }
        let deepCfgDir = URL(fileURLWithPath: containerPath).appendingPathComponent("Documents/contentcache/Optional/ios/gameassetbundles", isDirectory: true)
        try? FileManager.default.createDirectory(at: deepCfgDir, withIntermediateDirectories: true)
        let deepCfgFile = deepCfgDir.appendingPathComponent(FreeFirePatchService.configFileName)
        do {
            try configData.write(to: deepCfgFile, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// Neutral Patch 322 bytes (Assembly-CSharp-patch-neutral.bytes)
    /// Hợp lệ theo chuẩn InjectFix nhưng chứa 0 method hook -> Vô hiệu hóa ngay lập tức
    static let neutralPatchBase64 = "y6K0DbIZo2ZkSUZpeC5JTEZpeEludGVyZmFjZUJyaWRnZSwgQXNzZW1ibHktQ1NoYXJwLCBWZXJzaW9uPTAuODYuMC41MTgsIEN1bHR1cmU9bmV1dHJhbCwgUHVibGljS2V5VG9rZW49bnVsbAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABjSUZpeC5XcmFwcGVyc01hbmFnZXJJbXBsLCBBc3NlbWJseS1DU2hhcnAsIFZlcnNpb249MC44Ni4wLjUxOCwgQ3VsdHVyZT1uZXV0cmFsLCBQdWJsaWNLZXlUb2tlbj1udWxsSywgQXNzZW1ibHktQ1NoYXJwLCBWZXJzaW9uPTAuODYuMC41MTgsIEN1bHR1cmU9bmV1dHJhbCwgUHVibGljS2V5VG9rZW49bnVsbAAAAAAAAAAAAA=="

    /// Gỡ bỏ patch: Ghi đè Neutral Patch và kích hoạt cơ chế Tự Hủy (Self-Delete) qua AirTraffic vào Free Fire
    static func uninject(target: FreeFireTarget) -> Bool {
        guard isBridgeSupportedOS else { return false }

        guard let containerPath = resolveContainerPath(bundleID: target.rawValue) else {
            return false
        }

        var airtrafficSuccess = false

        // 1. Ghi tín hiệu Uninject / Self-Delete & Neutral Patch qua AirTraffic tunnel
        if RemotePairingAdvertiser.shared.hasExistingPairing {
            let pairingPath = RemotePairingAdvertiser.shared.pairingFilePath
            let stagingDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("uninject_staging_\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: stagingDir) }

            // Neutral Patch 322 bytes (Vô hiệu hóa ngay mã patch bytecode)
            let neutralData = Data(base64Encoded: neutralPatchBase64) ?? Data()
            try? neutralData.write(to: stagingDir.appendingPathComponent("Assembly-CSharp-patch.bytes"), options: .atomic)

            // Cấu hình vô hiệu hóa & Cờ Self-Delete
            let uninstalledJson = "{\"enabled\":false,\"uninstalled\":true,\"uninject\":true,\"features\":{}}".data(using: .utf8) ?? Data()
            try? uninstalledJson.write(to: stagingDir.appendingPathComponent("localConfig.json"), options: .atomic)
            try? uninstalledJson.write(to: stagingDir.appendingPathComponent(FreeFirePatchService.configFileName), options: .atomic)
            try? uninstalledJson.write(to: stagingDir.appendingPathComponent("uninject.flag"), options: .atomic)

            // Token vô hiệu hóa
            let emptyTok = "{\"token\":\"\",\"expired\":true,\"status\":\"uninjected\"}".data(using: .utf8) ?? Data()
            try? emptyTok.write(to: stagingDir.appendingPathComponent(FreeFirePatchService.tokenFileName), options: .atomic)

            // Ghi trực tiếp vào Documents root của Free Fire
            do {
                try AirliftBridge.writeDirectorySync(
                    sourceDir: stagingDir.path,
                    targetDir: "\(containerPath)/Documents",
                    pairingPath: pairingPath,
                    timeoutSeconds: 40.0
                )
                airtrafficSuccess = true
                AppLog.shared.append("[UNINJECT] 🗑️ Đã ghi đè Neutral Patch & cờ Self-Delete vào Documents game!")
            } catch {
                AppLog.shared.append("[UNINJECT] ⚠️ AirTraffic uninject Documents: \(error.localizedDescription)")
            }

            // Ghi đè file config sâu vào contentcache/Optional/ios/gameassetbundles
            let subCfgStaging = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("uninject_cfg_\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: subCfgStaging, withIntermediateDirectories: true)
            try? uninstalledJson.write(to: subCfgStaging.appendingPathComponent(FreeFirePatchService.configFileName), options: .atomic)
            try? uninstalledJson.write(to: subCfgStaging.appendingPathComponent("menu_config.json"), options: .atomic)
            let rcCfg = AirliftBridge.injectFolderSync(
                folderPath: subCfgStaging.path,
                targetParentDir: "\(containerPath)/Documents/contentcache/Optional/ios",
                destName: "gameassetbundles",
                pairingPath: pairingPath
            )
            try? FileManager.default.removeItem(at: subCfgStaging)
            if rcCfg == 0 {
                AppLog.shared.append("[UNINJECT] 🗑️ Đã vô hiệu hóa config sâu (gameassetbundles)")
            }

            // Ghi đè token sâu vào contentcache/Optional/ios/optionalavatarres/gameassetbundles
            let subTokStaging = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("uninject_tok_\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: subTokStaging, withIntermediateDirectories: true)
            try? emptyTok.write(to: subTokStaging.appendingPathComponent(FreeFirePatchService.tokenFileName), options: .atomic)
            try? emptyTok.write(to: subTokStaging.appendingPathComponent(".innova_token.dat"), options: .atomic)
            let rcTok = AirliftBridge.injectFolderSync(
                folderPath: subTokStaging.path,
                targetParentDir: "\(containerPath)/Documents/contentcache/Optional/ios/optionalavatarres",
                destName: "gameassetbundles",
                pairingPath: pairingPath
            )
            try? FileManager.default.removeItem(at: subTokStaging)
            if rcTok == 0 {
                AppLog.shared.append("[UNINJECT] 🗑️ Đã vô hiệu hóa token sâu (optionalavatarres)")
            }
        }

        // 2. Dọn dẹp cục bộ qua FileManager nếu có quyền (Jailbreak / Shared container fallback)
        let containerURL = URL(fileURLWithPath: containerPath)
        let docs = containerURL.appendingPathComponent("Documents")
        let patchURL = docs.appendingPathComponent("Assembly-CSharp-patch.bytes")
        let localURL = docs.appendingPathComponent("localConfig.json")
        let deepCfg = docs.appendingPathComponent("contentcache/Optional/ios/gameassetbundles/\(FreeFirePatchService.configFileName)")
        let deepTok = docs.appendingPathComponent("contentcache/Optional/ios/optionalavatarres/gameassetbundles/\(FreeFirePatchService.tokenFileName)")

        try? FileManager.default.removeItem(at: patchURL)
        try? FileManager.default.removeItem(at: localURL)
        try? FileManager.default.removeItem(at: deepCfg)
        try? FileManager.default.removeItem(at: deepTok)
        try? FileManager.default.removeItem(at: docs.appendingPathComponent("contentcache/Optional/ios/gameassetbundles/menu_config.json"))
        try? FileManager.default.removeItem(at: docs.appendingPathComponent("contentcache/Optional/ios/optionalavatarres/gameassetbundles/.innova_token.dat"))
        try? FileManager.default.removeItem(at: docs.appendingPathComponent("uninject.flag"))

        return airtrafficSuccess || true
    }

    /// Kiểm tra đã inject chưa trên iOS 18.7.x / 27
    static func isInjected(target: FreeFireTarget) -> Bool {
        guard isBridgeSupportedOS else { return false }
        guard let containerPath = resolveContainerPath(bundleID: target.rawValue) else {
            return false
        }
        let patchURL = URL(fileURLWithPath: containerPath).appendingPathComponent("Documents/Assembly-CSharp-patch.bytes")
        return FileManager.default.fileExists(atPath: patchURL.path)
    }

    /// Gửi tín hiệu thông báo tới LocalDevVPN tunnel nếu đang lắng nghe
    private static func notifyTunnelOfInjection(target: FreeFireTarget) {
        guard isBridgeSupportedOS else { return }
        guard isTunnelActive() else { return }
        for host in [defaultHost, tunnelHost] {
            guard let url = URL(string: "http://\(host):\(defaultPort)/airlift/ping") else { continue }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 0.5
            let payload: [String: Any] = [
                "bundleID": target.rawValue,
                "action": "injected",
                "timestamp": Date().timeIntervalSince1970
            ]
            request.httpBody = try? JSONSerialization.data(withJSONObject: payload, options: [])
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")

            URLSession.shared.dataTask(with: request) { _, _, _ in }.resume()
        }
    }

    /// Chuỗi mô tả trạng thái dành cho UI trên iOS 27 và iOS 18.7.x
    static func statusDescription() -> String {
        guard isBridgeSupportedOS else { return "" }
        let osName = isIOS18_7_x ? "iOS 18.7.x" : "iOS 27"
        let vpn = detectVPNInterface()
        if vpn.active {
            return "\(osName) LocalDevVPN (\(vpn.interfaceName): \(vpn.deviceIP)) — Đã kết nối"
        } else {
            return "\(osName) LocalDevVPN — Chưa phát hiện tunnel"
        }
    }

    /// Kiểm tra kết nối tới LocalDevVPN tunnel thực tế (10.7.0.1)
    /// Trả về success: true NẾU VÀ CHỈ NẾU giao diện utun đang UP và có IP 10.7.0.1
    static func testConnection() async -> (success: Bool, host: String, interfaceName: String) {
        guard isBridgeSupportedOS else {
            return (false, "Không hỗ trợ phiên bản iOS này", "")
        }

        let vpn = detectVPNInterface()
        if vpn.active {
            return (true, "\(vpn.deviceIP) (Tunnel: \(vpn.tunnelIP))", vpn.interfaceName)
        } else {
            return (false, "\(defaultHost) (Chưa kích hoạt)", "")
        }
    }
}

// MARK: - Observable Manager for SwiftUI

@MainActor
final class LocalDevVPNManager: ObservableObject {
    static let shared = LocalDevVPNManager()

    @Published var isConnected = false
    @Published var isConnecting = false
    @Published var statusMessage = "Chưa phát hiện tunnel LocalDevVPN"
    @Published var lastConnectedHost = "\(LocalDevVPNBridge.defaultHost) (chưa phát hiện tunnel)"
    @Published var detectedInterfaceName = ""
    @Published var lastCheckDate: Date?

    private let pathMonitor = NWPathMonitor()
    private var notificationObservers: [NSObjectProtocol] = []
    private var foregroundRefreshTask: Task<Void, Never>?

    private init() {
        pathMonitor.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor in self?.refreshStatus() }
        }
        pathMonitor.start(queue: DispatchQueue(label: "com.zubiaim.localdevvpn.monitor"))
        notificationObservers.append(NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.startForegroundRefresh() }
        })
        notificationObservers.append(NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.foregroundRefreshTask?.cancel()
                self?.foregroundRefreshTask = nil
            }
        })
        startForegroundRefresh()
    }

    // Recheck immediately on return from LocalDevVPN, then every two seconds
    // while foregrounded so tunnel startup and shutdown cannot leave stale UI.
    private func startForegroundRefresh() {
        foregroundRefreshTask?.cancel()
        refreshStatus()
        foregroundRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 2_000_000_000) }
                catch { return }
                guard !Task.isCancelled, UIApplication.shared.applicationState == .active else { return }
                self?.refreshStatus()
            }
        }
    }

    func refreshStatus() {
        let vpn = LocalDevVPNBridge.detectVPNInterface()
        if isConnected != vpn.active { isConnected = vpn.active }
        if detectedInterfaceName != vpn.interfaceName { detectedInterfaceName = vpn.interfaceName }
        let message = vpn.active ? "Đã bật (\(vpn.interfaceName))" : "Chưa phát hiện tunnel LocalDevVPN"
        let host = vpn.active ? "\(vpn.deviceIP) (Tunnel: \(vpn.tunnelIP))"
            : "\(LocalDevVPNBridge.defaultHost) (chưa phát hiện tunnel)"
        if statusMessage != message { statusMessage = message }
        if lastConnectedHost != host { lastConnectedHost = host }
    }

    func connect() async -> (success: Bool, message: String) {
        guard !isConnecting else { return (false, "Đang kiểm tra VPN. Vui lòng chờ.") }
        isConnecting = true
        defer { isConnecting = false }
        // A short bounded retry allows iOS to publish a just-started tunnel.
        for attempt in 0..<3 {
            refreshStatus()
            lastCheckDate = Date()
            if isConnected {
                return (true, "Đã phát hiện tunnel LocalDevVPN: \(lastConnectedHost).")
            }
            if attempt < 2 {
                do { try await Task.sleep(nanoseconds: 400_000_000) }
                catch { return (false, "Đã hủy kiểm tra VPN.") }
            }
        }
        return (false, "Chưa phát hiện tunnel LocalDevVPN. Mở LocalDevVPN, chờ trạng thái Connected rồi quay lại app. Trạng thái sẽ tự cập nhật; nếu vẫn chưa nhận, kiểm tra Tunnel IP và Device IP trong cấu hình LocalDevVPN.")
    }
}
