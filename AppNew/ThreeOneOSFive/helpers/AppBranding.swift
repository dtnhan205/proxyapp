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
            ("tabHome", [0x98, 0x8E, 0xD4, 0x61, 0x24, 0x25, 0xC6, 0x21, 0xD6, 0xB6, 0x49, 0xA4, 0xEF, 0xEB], [0xC8, 0xDC, 0x9B, 0x39, 0x7D, 0x05, 0x8F, 0x71, 0x97, 0x96, 0x06, 0xE6, 0xDA, 0xDD]),
            ("tabFiles", [0x9A, 0xC6, 0xAA, 0x32, 0xBB, 0xAB, 0x7E, 0xD9], [0xDC, 0xAF, 0xC6, 0x57, 0xC8]),
            ("tabPatches", [0x24, 0x4D, 0x58, 0x21, 0xA8, 0x46, 0x2A, 0xF3], [0x74, 0x2C, 0x2C, 0x42, 0xC0, 0x23, 0x59]),
            ("tabSettings", [0x14, 0x52, 0x61, 0x2A, 0x54, 0xF7, 0xB6, 0xC1], [0x47, 0x37, 0x15, 0x5E, 0x3D, 0x99, 0xD1, 0xB2]),
            ("tabWallpapers", [0xA0, 0x07, 0x55, 0x6B, 0xDA, 0x93, 0x61, 0x1D, 0x56, 0xC0], [0xF7, 0x66, 0x39, 0x07, 0xAA, 0xF2, 0x11, 0x78, 0x24, 0xB3]),
            ]
        ),
        LocaleBlock(
            locale: "vi",
            entries: [
            ("tabHome", [0x30, 0x07, 0x92, 0xBE, 0x52, 0x1D, 0x53, 0x92, 0x27, 0x77, 0xE5, 0xF6, 0xC7, 0xB3], [0x60, 0x55, 0xDD, 0xE6, 0x0B, 0x3D, 0x1A, 0xC2, 0x66, 0x57, 0xAA, 0xB4, 0xF2, 0x85]),
            ("tabFiles", [0xC3, 0x07, 0x33, 0x89, 0xAE, 0x90, 0xF0, 0x09], [0x97, 0xE6, 0x88, 0x0E, 0xDE]),
            ("tabPatches", [0xBE, 0xD9, 0xE8, 0x0A, 0x38, 0xFA, 0x3E, 0x7C], [0xEE, 0xB8, 0x9C, 0x69, 0x50]),
            ("tabSettings", [0x1C, 0x56, 0x55, 0x3D, 0xDF, 0x5B, 0xED, 0xCA, 0x90, 0x85, 0xF3], [0x5F, 0x95, 0xF5, 0x54, 0xFF, 0x9F, 0x7C, 0x2B, 0x2A, 0x32, 0x87]),
            ("tabWallpapers", [0x68, 0x2F, 0x2E, 0xDD, 0xAD, 0xF8, 0x7D, 0x1C, 0x9E, 0x6D, 0xEB], [0x20, 0xEC, 0x82, 0xB3, 0xC5, 0xD8, 0x13, 0xFD, 0x25, 0xEC, 0x85]),
            ]
        ),
        LocaleBlock(
            locale: "zhHans",
            entries: [
            ("tabHome", [0xF7, 0x93, 0x38, 0xEA, 0x2D, 0x96, 0x8C, 0xA0, 0xC1, 0xBF, 0xC1, 0x26, 0x5D, 0x53, 0xFA, 0x0F, 0x70, 0x82], [0xA7, 0xC1, 0x77, 0xB2, 0x74, 0xB6, 0xC5, 0xF0, 0x80, 0x9F, 0x8E, 0x64, 0x68, 0x65, 0xDA, 0x4B, 0x23, 0xD5]),
            ("tabFiles", [0xC2, 0x87, 0xE5, 0x6B, 0x98, 0xB4, 0x7B, 0x26], [0x24, 0x11, 0x62, 0x8F, 0x23, 0x02]),
            ("tabPatches", [0x10, 0x36, 0x96, 0x8E, 0xC0, 0xDC, 0xD2, 0xED], [0xF8, 0x97, 0x33, 0x6A, 0x78, 0x5D]),
            ("tabSettings", [0x90, 0x66, 0x4F, 0xD5, 0xAD, 0x4B, 0xAA, 0x5A], [0x78, 0xC8, 0xF1, 0x32, 0x10, 0xE5]),
            ("tabWallpapers", [0x11, 0x87, 0x0B, 0x8D, 0x57, 0x9C, 0x64, 0x36], [0xF4, 0x24, 0x8A, 0x6A, 0xED, 0x24]),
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
