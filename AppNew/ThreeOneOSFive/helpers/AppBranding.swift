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
            ("tabHome", [0xB2, 0xE4, 0x2B, 0x0D, 0x4B, 0x63, 0xD3, 0x32, 0x8E, 0x2F, 0x3E, 0x44, 0xCF, 0xA9], [0xE2, 0xB6, 0x64, 0x55, 0x12, 0x43, 0x9A, 0x62, 0xCF, 0x0F, 0x71, 0x06, 0xFA, 0x9F]),
            ("tabFiles", [0x6F, 0x36, 0xB3, 0xFC, 0x98, 0x24, 0xFA, 0x5D], [0x29, 0x5F, 0xDF, 0x99, 0xEB]),
            ("tabPatches", [0xB5, 0x6D, 0xE8, 0xCC, 0xB8, 0xB2, 0x23, 0x5B], [0xE5, 0x0C, 0x9C, 0xAF, 0xD0, 0xD7, 0x50]),
            ("tabSettings", [0x00, 0x5B, 0xAB, 0x95, 0x45, 0xF9, 0xBE, 0x00], [0x53, 0x3E, 0xDF, 0xE1, 0x2C, 0x97, 0xD9, 0x73]),
            ("tabWallpapers", [0xA8, 0xC2, 0x99, 0x37, 0xC3, 0x90, 0x91, 0xB4, 0x03, 0x00], [0xFF, 0xA3, 0xF5, 0x5B, 0xB3, 0xF1, 0xE1, 0xD1, 0x71, 0x73]),
            ]
        ),
        LocaleBlock(
            locale: "vi",
            entries: [
            ("tabHome", [0xCE, 0xEC, 0x76, 0xEF, 0xDB, 0x21, 0x82, 0x14, 0x9F, 0xF8, 0xE1, 0xDF, 0x7D, 0xD7], [0x9E, 0xBE, 0x39, 0xB7, 0x82, 0x01, 0xCB, 0x44, 0xDE, 0xD8, 0xAE, 0x9D, 0x48, 0xE1]),
            ("tabFiles", [0xCD, 0xE0, 0xB6, 0x8B, 0x36, 0x6F, 0x4D, 0x31], [0x99, 0x01, 0x0D, 0x0C, 0x46]),
            ("tabPatches", [0x16, 0x88, 0xDA, 0x0C, 0x56, 0xE0, 0x72, 0x50], [0x46, 0xE9, 0xAE, 0x6F, 0x3E]),
            ("tabSettings", [0xCE, 0xC9, 0xAE, 0xFD, 0xD7, 0x3C, 0xA1, 0xD6, 0x72, 0xC6, 0x31], [0x8D, 0x0A, 0x0E, 0x94, 0xF7, 0xF8, 0x30, 0x37, 0xC8, 0x71, 0x45]),
            ("tabWallpapers", [0x3D, 0x3A, 0xD1, 0x1A, 0x42, 0xDC, 0x18, 0x21, 0xF6, 0xC0, 0xE9], [0x75, 0xF9, 0x7D, 0x74, 0x2A, 0xFC, 0x76, 0xC0, 0x4D, 0x41, 0x87]),
            ]
        ),
        LocaleBlock(
            locale: "zhHans",
            entries: [
            ("tabHome", [0x36, 0xD3, 0xE4, 0x32, 0x89, 0xD2, 0x7B, 0xC2, 0x10, 0x6C, 0xDE, 0x77, 0x46, 0x4A, 0xC8, 0x00, 0x8F, 0x9C], [0x66, 0x81, 0xAB, 0x6A, 0xD0, 0xF2, 0x32, 0x92, 0x51, 0x4C, 0x91, 0x35, 0x73, 0x7C, 0xE8, 0x44, 0xDC, 0xCB]),
            ("tabFiles", [0x5F, 0xC4, 0x4E, 0xDA, 0x8C, 0x19, 0x2D, 0xDE], [0xB9, 0x52, 0xC9, 0x3E, 0x37, 0xAF]),
            ("tabPatches", [0xE8, 0x0C, 0x60, 0x29, 0x3E, 0x3E, 0xB7, 0x86], [0x00, 0xAD, 0xC5, 0xCD, 0x86, 0xBF]),
            ("tabSettings", [0x87, 0x21, 0x05, 0x5B, 0xC3, 0xE5, 0xE8, 0xA5], [0x6F, 0x8F, 0xBB, 0xBC, 0x7E, 0x4B]),
            ("tabWallpapers", [0xCA, 0xFE, 0x03, 0xE7, 0xCB, 0x4D, 0x4A, 0x0E], [0x2F, 0x5D, 0x82, 0x00, 0x71, 0xF5]),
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
