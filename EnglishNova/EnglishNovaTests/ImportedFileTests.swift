import UIKit
import XCTest
@testable import EnglishNova

/// A file the learner chooses becomes text, whatever kind it is, or the reason is said.
final class ImportedFileTests: XCTestCase {
    private let story = "Every morning Sara walks to the small library near her house and reads one chapter of a book about the sea before she goes to work at the hospital in town."

    private func file(_ name: String, _ data: Data) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    private func failure(_ name: String, _ data: Data) async throws -> ImportedFile.Failure? {
        do { _ = try await ImportedFile.text(of: file(name, data)); return nil } catch { return error as? ImportedFile.Failure }
    }

    func testTextIsReadInEveryEncoding() async throws {
        let arabic = Array(repeating: "ذهبت سارة إلى المكتبة", count: 8).joined(separator: "\n")
        let windows = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.windowsArabic.rawValue)))
        for encoding in [String.Encoding.utf8, .utf16, windows] {
            let read = try await ImportedFile.text(of: file("a.txt", XCTUnwrap(arabic.data(using: encoding))))
            XCTAssertEqual(read, arabic)
        }
    }

    func testAWordDocumentIsRead() async throws {
        let data = try XCTUnwrap(Data(base64Encoded: "UEsDBBQAAAAIAJuJn13HHBc8CgAAAAgAAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbLMJqSxILda3AwBQSwMEFAAAAAgAm4mfXSBuzcHcAAAARgEAABEAAAB3b3JkL2RvY3VtZW50LnhtbG2QwU7DMAyGX8XKnRVuaGq7E7zA4AHcxlujpXaVpGQ7w7vAhSPv0r0NziaEhDjkj2N/+mO73hxHDy8UohNuzN3q1gBxL9bxvjHPT48392bT1nltpZ9H4gTKc1znxhxNyXdiT+WeioQiqX1QvxOMElhdYIsBIaM/REgCaSCII3oP3nUBlWPCAAPpkTkSIFsIhDaCMEE/4JS0JjtA6EQOgJ3M6WpDmqKdBA31uRe6/JAlKHVFBomTS+jBsZYyr+qqNFg0XHT62/v59fwGy9fysbwvn//Q1c/I1e9O2m9QSwECFAMUAAAACACbiZ9dxxwXPAoAAAAIAAAAEwAAAAAAAAAAAAAAgAEAAAAAW0NvbnRlbnRfVHlwZXNdLnhtbFBLAQIUAxQAAAAIAJuJn10gbs3B3AAAAEYBAAARAAAAAAAAAAAAAACAATsAAAB3b3JkL2RvY3VtZW50LnhtbFBLBQYAAAAAAgACAIAAAABGAQAAAAA="))
        let read = try await ImportedFile.text(of: file("a.docx", data))
        XCTAssertTrue(read.hasPrefix(story))
        XCTAssertTrue(read.hasSuffix("كل صباح"))
    }

    func testAPDFIsRead() async throws {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let data = UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            context.beginPage()
            (story as NSString).draw(in: page.insetBy(dx: 40, dy: 40), withAttributes: [.font: UIFont.systemFont(ofSize: 18)])
        }
        let read = try await ImportedFile.text(of: file("a.pdf", data))
        XCTAssertGreaterThanOrEqual(ImportedFile.wordCount(read), ImportedFile.leastWords)
        XCTAssertTrue(read.contains("library"))
    }

    func testRichTextIsRead() async throws {
        let rich = try NSAttributedString(string: story).data(from: NSRange(location: 0, length: (story as NSString).length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
        let read = try await ImportedFile.text(of: file("a.rtf", rich))
        XCTAssertEqual(read, story)
    }

    func testEveryFailureHasItsOwnReason() async throws {
        let short = try await failure("a.txt", Data("Too short.".utf8))
        XCTAssertEqual(short, .noText)
        let empty = try await failure("a.txt", Data())
        XCTAssertEqual(empty, .unreadable)
        let old = try await failure("a.doc", Data([0xD0, 0xCF, 0x11, 0xE0, 0, 0, 0, 0]))
        XCTAssertEqual(old, .oldWord)
        let broken = try await failure("a.pdf", Data("%PDF-1.4 nothing".utf8))
        XCTAssertNotNil(broken)
        let zip = try await failure("a.docx", Data([0x50, 0x4B, 0x03, 0x04] + [UInt8](repeating: 0, count: 60)))
        XCTAssertEqual(zip, .unreadable)
    }
}
