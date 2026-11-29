import CetusCodings
import CoreFoundation
import Foundation

@main
struct MarkdownEncodingTests {
    static func main() throws {
        let unicode = "# 中文、日本語、한글\n\nالعربية हिन्दी Ελληνικά 🧪"
        let marked: [(String.Encoding, [UInt8])] = [
            (.utf8, [0xEF, 0xBB, 0xBF]),
            (.utf16LittleEndian, [0xFF, 0xFE]),
            (.utf16BigEndian, [0xFE, 0xFF]),
            (.utf32LittleEndian, [0xFF, 0xFE, 0x00, 0x00]),
            (.utf32BigEndian, [0x00, 0x00, 0xFE, 0xFF]),
        ]
        for (encoding, mark) in marked {
            try verifyRoundTrip(unicode, using: encoding, mark: mark)
            try verifyRoundTrip(unicode, using: encoding)
        }
        try verifyRoundTrip("", using: .utf8)

        try verifyRoundTrip(
            "# 中文文档\n\n这是一个使用简体中文编写的 Markdown 示例，可以正常显示标题、正文和表格。",
            using: legacy(.EUC_CN))
        try verifyRoundTrip(
            "# 中文阅读\n\n这里使用简体中文，包含额外字符丂，以及数学公式和文本。",
            using: legacy(.GBK_95))
        try verifyRoundTrip(
            "# 中文文字\n\n这是中文编码文件，包含补充字符𠀀和常见字符。",
            using: legacy(.GB_18030_2000))
        try verifyRoundTrip(
            "# 繁體中文文件\n\n這是一份使用繁體中文撰寫的 Markdown 文件，包含標題、段落和表格。",
            using: legacy(.big5))

        let japanese = "# 日本語の文書\n\nこれは日本語で書かれた文書です。見出しや文章を確認します。"
        for encoding in [String.Encoding.shiftJIS, .japaneseEUC, .iso2022JP] {
            try verifyRoundTrip(japanese, using: encoding)
        }
        try verifyRoundTrip(
            "# 한국어 문서\n\n이 문서는 한국어로 작성했습니다. 제목과 본문을 확인할 수 있습니다.",
            using: legacy(.EUC_KR))
        try verifyRoundTrip(
            "# Русский текст\n\nЭтот документ содержит заголовок, таблицу и обычный текст.",
            using: .windowsCP1251)

        let french = "# Un café\n\nVoici un exemple français avec des caractères accentués et des guillemets « typographiques »."
        try verifyRoundTrip(french, using: .windowsCP1252)
        let latin = try TextFileEncoding.decode(french.data(using: .windowsCP1252)!)
        let edited = latin.text + " 🧪"
        precondition(latin.format.encode(edited) == Data(edited.utf8))

        let malformed = Data([0xEF, 0xBB, 0xBF, 0xFF])
        do {
            _ = try TextFileEncoding.decode(malformed)
            preconditionFailure("Malformed UTF-8 with a byte-order mark must fail.")
        } catch CocoaError.fileReadInapplicableStringEncoding {
            // The mark identifies UTF-8, so this input cannot be decoded as legacy text.
        }
    }

    private static func legacy(_ encoding: CFStringEncodings) -> String.Encoding {
        .init(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(encoding.rawValue)))
    }

    private static func verifyRoundTrip(_ text: String, using encoding: String.Encoding,
                                        mark: [UInt8] = []) throws {
        let bytes = Data(mark) + text.data(using: encoding, allowLossyConversion: false)!
        let decoded = try TextFileEncoding.decode(bytes)
        precondition(decoded.text == text, "Incorrectly detected \(encoding).")
        precondition(decoded.format.encode(decoded.text) == bytes, "Altered bytes for \(encoding).")
    }
}
