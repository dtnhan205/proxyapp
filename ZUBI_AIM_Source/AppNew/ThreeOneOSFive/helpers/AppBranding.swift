// GENERATED FILE — DO NOT EDIT BY HAND
//
// Nguồn: tools/gen_branding.py
// Build script sẽ regenerate file này mỗi lần build. Đổi brand strings
// tại BRAND_STRINGS trong gen_branding.py, KHÔNG sửa trực tiếp file này.
//
// Mục đích: tránh cracker `strings` ra binary và đổi tên app sang "FooBar"
// để rebrand. Plaintext không tồn tại trong binary, chỉ có hex byte + key.
// Runtime XOR-decode khi cần hiển thị (cached).

import Foundation

enum AppBranding {

    /// Tham chiếu 1 entry đã XOR-encode. Positional tuple `(name, key, ct)`.
    private typealias EntryTuple = (String, [UInt8], [UInt8])

    /// Nhóm các entry của 1 locale. Init nhận mảng tuple và zip thành dictionary.
    private struct LocaleBlock {
        let locale: String
        let entries: [String: [UInt8]]   // name → ct
        let keys:    [String: [UInt8]]   // name → key
        init(locale: String, entries: [EntryTuple]) {
            self.locale = locale
            var ctMap: [String: [UInt8]] = [:]
            var keyMap: [String: [UInt8]] = [:]
            for (name, k, ct) in entries {
                ctMap[name] = ct
                keyMap[name] = k
            }
            self.entries = ctMap
            self.keys = keyMap
        }
    }

    /// Dữ liệu đã encode, key theo locale. Plaintext KHÔNG tồn tại trong binary.
    private static let blocks: [LocaleBlock] = [
        LocaleBlock(
            locale: "en",
            entries: [
            ("tabHome", [0x1D, 0xC2, 0x71, 0xA4, 0xD3, 0xFA, 0x0D, 0xC0], [0x47, 0x97, 0x33, 0xED, 0xF3, 0xBB, 0x44, 0x8D]),
            ("tabFiles", [0xF5, 0x70, 0x90, 0x8E, 0xB4, 0x3F, 0xCF, 0x8E], [0xB3, 0x19, 0xFC, 0xEB, 0xC7]),
            ("tabPatches", [0x17, 0x37, 0x91, 0xBF, 0x10, 0x0A, 0x62, 0x48], [0x47, 0x56, 0xE5, 0xDC, 0x78, 0x6F, 0x11]),
            ("tabSettings", [0x52, 0xBA, 0xBB, 0x73, 0x22, 0xD1, 0x27, 0x2C], [0x01, 0xDF, 0xCF, 0x07, 0x4B, 0xBF, 0x40, 0x5F]),
            ("tabWallpapers", [0x0B, 0x2E, 0x6A, 0xFC, 0x1F, 0x5E, 0x2E, 0x92, 0x4E, 0x63], [0x5C, 0x4F, 0x06, 0x90, 0x6F, 0x3F, 0x5E, 0xF7, 0x3C, 0x10]),
            ]
        ),
        LocaleBlock(
            locale: "vi",
            entries: [
            ("tabHome", [0x52, 0xF6, 0x5F, 0xF1, 0xF4, 0x73, 0xFA, 0x4D], [0x08, 0xA3, 0x1D, 0xB8, 0xD4, 0x32, 0xB3, 0x00]),
            ("tabFiles", [0x1B, 0x61, 0x86, 0xD0, 0xD5, 0x55, 0x5D, 0xC9], [0x4F, 0x80, 0x3D, 0x57, 0xA5]),
            ("tabPatches", [0x60, 0xB0, 0x69, 0xE2, 0xA0, 0xCA, 0xFB, 0xAA], [0x30, 0xD1, 0x1D, 0x81, 0xC8]),
            ("tabSettings", [0xA2, 0x7A, 0x39, 0x51, 0x0A, 0x3B, 0x24, 0x12, 0x9E, 0xE8, 0xD4], [0xE1, 0xB9, 0x99, 0x38, 0x2A, 0xFF, 0xB5, 0xF3, 0x24, 0x5F, 0xA0]),
            ("tabWallpapers", [0x61, 0x4B, 0xD9, 0x45, 0xCE, 0x89, 0xFF, 0x0A, 0xB0, 0x28, 0xA2], [0x29, 0x88, 0x75, 0x2B, 0xA6, 0xA9, 0x91, 0xEB, 0x0B, 0xA9, 0xCC]),
            ]
        ),
        LocaleBlock(
            locale: "zhHans",
            entries: [
            ("tabHome", [0x2E, 0x88, 0x4C, 0xFE, 0x0A, 0x35, 0x23, 0xCC], [0x74, 0xDD, 0x0E, 0xB7, 0x2A, 0x74, 0x6A, 0x81]),
            ("tabFiles", [0x30, 0x84, 0x6E, 0x41, 0x7E, 0x17, 0xEA, 0xCC], [0xD6, 0x12, 0xE9, 0xA5, 0xC5, 0xA1]),
            ("tabPatches", [0xC6, 0x47, 0x50, 0x8A, 0x09, 0x8E, 0xB2, 0xDA], [0x2E, 0xE6, 0xF5, 0x6E, 0xB1, 0x0F]),
            ("tabSettings", [0x0B, 0x9F, 0xDB, 0x4A, 0x48, 0x86, 0x2B, 0x4B], [0xE3, 0x31, 0x65, 0xAD, 0xF5, 0x28]),
            ("tabWallpapers", [0x62, 0x6F, 0x63, 0x9F, 0x3D, 0xFE, 0xDC, 0x54], [0x87, 0xCC, 0xE2, 0x78, 0x87, 0x46]),
            ]
        )
    ]

    // MARK: - Lazy cache (chỉ decode 1 lần / locale).

    private static var cache: [String: [String: String]] = [:]

    private static func decode(key: [UInt8], ct: [UInt8]) -> String {
        var out = [UInt8](repeating: 0, count: ct.count)
        for i in 0..<ct.count {
            out[i] = ct[i] ^ key[i % key.count]
        }
        return String(bytes: out, encoding: .utf8) ?? ""
    }

    private static func decodedMap(for locale: String) -> [String: String] {
        if let cached = cache[locale] { return cached }
        guard let block = blocks.first(where: { $0.locale == locale }) else {
            // Fallback về "en" nếu locale không có (vd en-GB, zh-Hant).
            if locale != "en" {
                return decodedMap(for: "en")
            }
            return [:]
        }
        var map: [String: String] = [:]
        for (name, ct) in block.entries {
            guard let key = block.keys[name] else { continue }
            map[name] = decode(key: key, ct: ct)
        }
        cache[locale] = map
        return map
    }

    // MARK: - Public API

    /// Trả về brand string đã decode cho locale hiện tại.
    /// - Parameters:
    ///   - name: tên entry, ví dụ "tabHome", "tabFiles", "tabSettings".
    ///   - locale: "en", "vi", hoặc "zh-Hans" (map nội bộ sang key).
    static func string(_ name: String, locale: String) -> String {
        let key = canonicalLocale(locale)
        return decodedMap(for: key)[name] ?? ""
    }

    /// Map locale code sang key trong `blocks`. iOS trả "zh-Hans" → "zhHans".
    private static func canonicalLocale(_ locale: String) -> String {
        switch locale {
        case "zh-Hans", "zhHans": return "zhHans"
        case "vi":                return "vi"
        case "en":                return "en"
        default:                  return "en"
        }
    }
}
