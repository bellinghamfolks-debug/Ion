import Compression
import Foundation
import PDFKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Reads the text of a file the learner chose: PDF, Word, plain text, RTF, a web page, or a picture of a page.
/// Everything is read on the phone.
enum ImportedFile {
    enum Failure: Error, Equatable {
        /// It couldn't be opened: not downloaded yet, no permission, or damaged.
        case unreadable
        case locked
        case oldWord
        case noText

        var message: String {
            switch self {
            case .unreadable:
                return LE("تعذر فتح الملف. إن كان في iCloud فافتحه مرة في تطبيق «الملفات» حتى يُنزَّل، ثم اختره من جديد.",
                          "The file could not be opened. If it is in iCloud, open it once in the Files app so it downloads, then choose it again.")
            case .locked: return LE("هذا الملف محمي بكلمة مرور. احفظ نسخة منه دون حماية ثم اخترها.", "This file is protected by a password. Save a copy without protection, then choose it.")
            case .oldWord: return LE("هذا ملف Word قديم. احفظه بصيغة docx أو PDF ثم اختره.", "This is an old Word file. Save it as docx or PDF, then choose it.")
            case .noText: return LE("لم نجد نصًا يكفي في هذا الملف. نحتاج إلى 25 كلمة على الأقل.", "There isn't enough text in this file. At least 25 words are needed.")
            }
        }
    }

    static let leastWords = 25, mostCharacters = 12_000
    /// Pages read from pictures. More than these would take minutes.
    private static let mostScannedPages = 8
    private static let word = UTType("org.openxmlformats.wordprocessingml.document")

    static var types: [UTType] {
        [.pdf, .plainText, .text, .rtf, .html, .image] + [word, UTType("com.microsoft.word.doc")].compactMap { $0 }
    }

    static func wordCount(_ text: String) -> Int { text.split(whereSeparator: \.isWhitespace).count }

    static func text(of url: URL) async throws -> String {
        let kind = url.pathExtension.lowercased()
        let data = try await Task.detached(priority: .userInitiated) { try read(url) }.value
        let found = try await text(in: data, kind: kind).trimmingCharacters(in: .whitespacesAndNewlines)
        guard wordCount(found) >= leastWords else { throw Failure.noText }
        return String(found.prefix(mostCharacters))
    }

    /// Asks for the file the way iCloud and other providers expect, so one that isn't on the phone yet is downloaded first.
    private static func read(_ url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let coordinator = NSFileCoordinator()
        let patience = DispatchWorkItem { coordinator.cancel() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 60, execute: patience)
        defer { patience.cancel() }
        var problem: NSError?
        var data: Data?
        coordinator.coordinate(readingItemAt: url, options: [], error: &problem) { data = try? Data(contentsOf: $0) }
        guard let data, !data.isEmpty else { throw Failure.unreadable }
        return data
    }

    static func text(in data: Data, kind: String) async throws -> String {
        // The first bytes say what it is even when the name doesn't.
        if kind == "pdf" || data.starts(with: Array("%PDF".utf8)) { return try await pdf(data) }
        if data.starts(with: [0x50, 0x4B, 0x03, 0x04]) {
            guard let xml = Zip.entry("word/document.xml", in: data) else { throw Failure.unreadable }
            return WordText.read(xml)
        }
        if data.starts(with: [0xD0, 0xCF, 0x11, 0xE0]) { throw Failure.oldWord }
        if let image = UIImage(data: data) { return await TextRecognizer.recognize(image, languages: ["ar-SA", "en-US"]) }
        if kind == "rtf" || data.starts(with: Array("{\\rtf".utf8)) {
            guard let text = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil).string else { throw Failure.unreadable }
            return text
        }
        if ["html", "htm"].contains(kind) { return try await page(data) }
        return try plain(data)
    }

    /// Text files don't say how they were written: UTF-8 first, then the older Arabic encoding.
    static func plain(_ data: Data) throws -> String {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]), let text = String(data: data, encoding: .utf16) { return text }
        if let text = String(data: data, encoding: .utf8) { return text }
        let arabic = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.windowsArabic.rawValue)))
        guard let text = String(data: data, encoding: arabic) ?? String(data: data, encoding: .isoLatin1) else { throw Failure.unreadable }
        return text
    }

    /// Web pages are read by the system on the main thread only.
    @MainActor
    private static func page(_ data: Data) throws -> String {
        guard let text = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.html, .characterEncoding: String.Encoding.utf8.rawValue],
                                                 documentAttributes: nil).string else { throw Failure.unreadable }
        return text
    }

    private static func pdf(_ data: Data) async throws -> String {
        guard let document = PDFDocument(data: data) else { throw Failure.unreadable }
        guard !document.isLocked else { throw Failure.locked }
        if let text = document.string, wordCount(text) >= leastWords { return text }
        // Scanned pages: read the pictures of them.
        var text = ""
        for index in 0..<min(document.pageCount, mostScannedPages) {
            guard let page = document.page(at: index) else { continue }
            text += await TextRecognizer.recognize(page.thumbnail(of: CGSize(width: 1_700, height: 2_300), for: .mediaBox), languages: ["ar-SA", "en-US"]) + "\n"
            if text.count >= mostCharacters { break }
        }
        return text
    }
}

/// The text inside a Word document's main part.
private final class WordText: NSObject, XMLParserDelegate {
    private var text = ""
    private var inText = false

    static func read(_ xml: Data) -> String {
        let reader = WordText(), parser = XMLParser(data: xml)
        parser.delegate = reader
        parser.parse()
        return reader.text
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        switch name {
        case "w:t": inText = true
        case "w:tab": text += " "
        case "w:br": text += "\n"
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "w:t" { inText = false }
        if name == "w:p" { text += "\n" }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { if inText { text += string } }
}

/// Takes one file out of a zip archive, which is what a Word document is.
enum Zip {
    private static let most = 40_000_000

    static func entry(_ name: String, in data: Data) -> Data? {
        let bytes = [UInt8](data)
        func number(_ at: Int, _ size: Int) -> Int? {
            guard at >= 0, at + size <= bytes.count else { return nil }
            return (0..<size).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) }
        }
        // The list of files is at the end, before a comment of at most 65535 bytes.
        guard bytes.count > 22 else { return nil }
        guard let end = stride(from: bytes.count - 22, through: max(0, bytes.count - 22 - 65_535), by: -1).first(where: { number($0, 4) == 0x0605_4B50 }),
              let count = number(end + 10, 2), var at = number(end + 16, 4) else { return nil }
        for _ in 0..<count {
            guard number(at, 4) == 0x0201_4B50, let method = number(at + 10, 2), let packed = number(at + 20, 4), let size = number(at + 24, 4),
                  let nameLength = number(at + 28, 2), let extra = number(at + 30, 2), let comment = number(at + 32, 2), let local = number(at + 42, 4),
                  at + 46 + nameLength <= bytes.count else { return nil }
            if String(decoding: bytes[(at + 46)..<(at + 46 + nameLength)], as: UTF8.self) == name {
                guard size > 0, size <= most, let localName = number(local + 26, 2), let localExtra = number(local + 28, 2) else { return nil }
                let start = local + 30 + localName + localExtra
                guard start + packed <= bytes.count else { return nil }
                let part = Array(bytes[start..<(start + packed)])
                return method == 0 ? Data(part) : (method == 8 ? inflate(part, size: size) : nil)
            }
            at += 46 + nameLength + extra + comment
        }
        return nil
    }

    private static func inflate(_ packed: [UInt8], size: Int) -> Data? {
        var output = [UInt8](repeating: 0, count: size)
        let written = compression_decode_buffer(&output, size, packed, packed.count, nil, COMPRESSION_ZLIB)
        return written == size ? Data(output) : nil
    }
}

/// The system's own file chooser, which hands over a copy. A file that is only in iCloud is downloaded by the system before it
/// arrives, and there is no permission to lose, both of which could make the other chooser do nothing.
struct FileChooser: UIViewControllerRepresentable {
    let types: [UTType]
    /// Nil when the learner changed their mind.
    let onDone: (URL?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onDone: (URL?) -> Void
        init(onDone: @escaping (URL?) -> Void) { self.onDone = onDone }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { onDone(urls.first) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { onDone(nil) }
    }
}
