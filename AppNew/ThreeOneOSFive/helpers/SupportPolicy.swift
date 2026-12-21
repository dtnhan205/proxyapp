import Foundation

enum ExploitSupportPolicy {
    static let verifiedIOS16Range = "16.0–16.7.x"
    static let verifiedIOS17Range = "17.0–17.7.x"
    static let verifiedIOS18Range = "18.0–18.7.1"
    static let verifiedIOS18FallbackRange = "18.7.2–18.7.10 (hotd0g)"
    static let verifiedIOS26Range = "26.0–26.7.x (bad_query / hotd0g)"
    static let verifiedIOS27Range = "27.0–27.x (bad_query / hotd0g)"

    static let verifiedIOS18Builds: [(version: String, build: String)] = [
        ("18.7.2", "22H110"),
        ("18.7.3", "22H120"),
        ("18.7.4", "22H130"),
        ("18.7.5", "22H140"),
        ("18.7.6", "22H150"),
        ("18.7.7", "22H160"),
        ("18.7.8", "22H170"),
        ("18.7.9", "22H180"),
        ("18.7.10", "22H190")
    ]

    static let verifiedIOS27Builds: [(beta: Int, publicBeta: Int?, build: String)] = [
        (1, nil, "24A5355q"),
        (2, nil, "24A5370h"),
        (3, 1, "24A5380h"),
        (4, 2, "24A5390f"),
        (0, nil, "24A435"),
        (0, nil, "24A437"),
        (0, nil, "24A440"), // iOS 27.0.1
        (0, nil, "24A441"), // iOS 27.0.1
        (0, nil, "24B83"),
        (0, nil, "24B5055e"),
        (0, nil, "24C5061e"),
        (0, nil, "24C5070e")
    ]

    static func iOS27BetaNumber(for build: String) -> Int? {
        verifiedIOS27Builds.first { $0.build == build }?.beta
    }

    static func iOS27PublicBetaNumber(for build: String) -> Int? {
        verifiedIOS27Builds.first { $0.build == build }?.publicBeta
    }

    static func supportsKernelExploit(major: Int, minor: Int, patch: Int) -> Bool {
        guard minor >= 0, patch >= 0 else { return false }

        if major == 16 {
            // UI hỗ trợ iOS 16.0–16.7.x (theo yêu cầu). Offset kexploit vẫn giữ
            // nguyên (xem `kexploit/offsets.m`) — chỉ TEXT/UI/policy ở đây.
            // Thiết bị iOS 16 sẽ được mark "supported" nhưng kernel exploit
            // thực tế sẽ fail ở runtime cho tới khi bổ sung offset.
            return minor <= 7
        }

        if major == 17 {
            return minor <= 7
        }

        if major == 18 {
            return minor < 7 || (minor == 7 && patch <= 1)
        }

        return false
    }

    static func supportsBadQuery(major: Int) -> Bool {
        major == 26 || major == 27
    }

    static func supportsBlobSwapFallback(major: Int) -> Bool {
        (15...27).contains(major)
    }

    static func isSupported(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        if supportsKernelExploit(major: major, minor: minor, patch: patch) {
            return true
        }

        // iOS 26.0 – 27.x: Ưu tiên bad_query / worse_query trước
        if supportsBadQuery(major: major) {
            return true
        }

        // Các phiên bản iOS còn lại trong dải 15–27.x (vd 18.7.2–18.7.10): fallback sang hotd0g (BlobSwap)
        if supportsBlobSwapFallback(major: major) {
            return true
        }

        return false
    }
}
