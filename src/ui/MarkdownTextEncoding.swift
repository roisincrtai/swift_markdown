import CoreFoundation
import Foundation

struct MarkdownTextEncoding {
    private let encoding: String.Encoding
    private var byteOrderMark = Data()

    static let utf8 = MarkdownTextEncoding(encoding: .utf8)

    // UTF-32LE shares its first two bytes with UTF-16LE.
    private static let markedEncodings: [MarkdownTextEncoding] = [
        MarkdownTextEncoding(encoding: .utf32LittleEndian, byteOrderMark: Data([0xFF, 0xFE, 0x00, 0x00])),
        MarkdownTextEncoding(encoding: .utf32BigEndian, byteOrderMark: Data([0x00, 0x00, 0xFE, 0xFF])),
        MarkdownTextEncoding(encoding: .utf8, byteOrderMark: Data([0xEF, 0xBB, 0xBF])),
        MarkdownTextEncoding(encoding: .utf16LittleEndian, byteOrderMark: Data([0xFF, 0xFE])),
        MarkdownTextEncoding(encoding: .utf16BigEndian, byteOrderMark: Data([0xFE, 0xFF])),
    ]

    private static let wideUnicode: [String.Encoding] = [
        .utf32LittleEndian, .utf32BigEndian, .utf16LittleEndian, .utf16BigEndian,
    ]
    private static let iso2022: [String.Encoding] = [
        .iso2022JP, foundationEncoding(.ISO_2022_CN), foundationEncoding(.ISO_2022_KR),
    ]
    private static let cjkEncodings: [String.Encoding] = [
        foundationEncoding(.EUC_CN), foundationEncoding(.GBK_95), foundationEncoding(.GB_18030_2000),
        foundationEncoding(.big5), foundationEncoding(.big5_HKSCS_1999),
        .shiftJIS, .japaneseEUC, foundationEncoding(.EUC_KR), foundationEncoding(.dosKorean),
    ]

    static func decode(_ data: Data) throws -> (text: String, format: MarkdownTextEncoding) {
        if let format = markedEncodings.first(where: { data.starts(with: $0.byteOrderMark) }) {
            guard let text = String(data: data.dropFirst(format.byteOrderMark.count), encoding: format.encoding) else {
                throw CocoaError(.fileReadInapplicableStringEncoding)
            }
            return (text, format)
        }

        // Check unmarked wide Unicode and ISO-2022 before accepting ASCII as UTF-8.
        if data.contains(0),
           let detected = detect(data, suggestions: wideUnicode, restricted: true) ?? unmarkedUTF16(data) {
            return detected
        }
        if data.range(of: Data([0x1B, 0x24])) != nil,
           let detected = detect(data, suggestions: iso2022, restricted: true) {
            return detected
        }
        if let text = String(data: data, encoding: .utf8) {
            return (text, .utf8)
        }
        if let detected = detect(data, suggestions: cjkEncodings) {
            return detected
        }
        throw CocoaError(.fileReadInapplicableStringEncoding)
    }

    func encode(_ text: String) -> Data {
        if let data = text.data(using: encoding, allowLossyConversion: false) {
            return byteOrderMark + data
        }
        return Data(text.utf8)
    }

    private static func foundationEncoding(_ encoding: CFStringEncodings) -> String.Encoding {
        String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(encoding.rawValue)))
    }

    private static func unmarkedUTF16(_ data: Data) -> (text: String, format: MarkdownTextEncoding)? {
        guard data.count.isMultiple(of: 2) else { return nil }
        // ASCII characters in mixed text put their zero byte consistently on one side.
        var alignment = 0
        for (offset, byte) in data.prefix(64 * 1024).enumerated() where byte == 0 {
            alignment += offset.isMultiple(of: 2) ? -1 : 1
        }
        guard alignment != 0 else { return nil }
        let encoding: String.Encoding = alignment > 0 ? .utf16LittleEndian : .utf16BigEndian
        guard let text = String(data: data, encoding: encoding), !text.contains("\u{0}") else { return nil }
        return (text, MarkdownTextEncoding(encoding: encoding))
    }

    private static func detect(_ data: Data, suggestions: [String.Encoding], restricted: Bool = false)
        -> (text: String, format: MarkdownTextEncoding)? {
        let options: [StringEncodingDetectionOptionsKey: Any] = [
            .allowLossyKey: false,
            .suggestedEncodingsKey: suggestions.map(\.rawValue),
            .useOnlySuggestedEncodingsKey: restricted,
        ]
        var decoded: NSString?
        var usedLossyConversion: ObjCBool = false
        let encoding = NSString.stringEncoding(for: data, encodingOptions: options, convertedString: &decoded,
                                               usedLossyConversion: &usedLossyConversion)
        guard encoding != 0, !usedLossyConversion.boolValue, let decoded else { return nil }
        return (decoded as String, MarkdownTextEncoding(encoding: String.Encoding(rawValue: encoding)))
    }
}
