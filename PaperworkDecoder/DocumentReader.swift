import Foundation
import PDFKit
import UIKit
import UniformTypeIdentifiers

/// Reads text from a file the user picks in the Files app — entirely on-device.
/// • PDFs with a text layer: the text is extracted directly (exact, fast).
/// • Scanned PDFs (no text layer): each page is rendered and read with Vision OCR.
/// • Images (JPEG, PNG, HEIC, TIFF…): Vision OCR.
/// • Plain text / RTF: read as text.
enum DocumentReader {
  static let maxPages = 6
  static let supportedTypes: [UTType] = [.pdf, .image, .plainText, .rtf, .text]

  enum ReadError: LocalizedError {
    case unreadable, unsupported, empty
    var errorDescription: String? {
      switch self {
      case .unreadable: return "Couldn't open that file. Try saving it to Files first, or pick another one."
      case .unsupported: return "This file type isn't supported. Pick a PDF, a photo or a text file."
      case .empty: return "No text found in that file. If it's a scan, try a sharper copy."
      }
    }
  }

  struct Result: Sendable {
    var text: String
    var pagesRead: Int
    var totalPages: Int
    var usedOCR: Bool
  }

  static func read(_ url: URL) async throws -> Result {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }

    let type = UTType(filenameExtension: url.pathExtension) ?? .data
    if type.conforms(to: .pdf) { return try await readPDF(url) }
    if type.conforms(to: .image) {
      guard let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { throw ReadError.unreadable }
      let text = try await LetterReader.text(from: image)
      guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ReadError.empty }
      return Result(text: text, pagesRead: 1, totalPages: 1, usedOCR: true)
    }
    if type.conforms(to: .rtf) {
      guard let attr = try? NSAttributedString(url: url, options: [.documentType: NSAttributedString.DocumentType.rtf],
                                               documentAttributes: nil) else { throw ReadError.unreadable }
      return try textResult(attr.string)
    }
    if type.conforms(to: .text) || type.conforms(to: .plainText) {
      guard let data = try? Data(contentsOf: url) else { throw ReadError.unreadable }
      let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
      return try textResult(text)
    }
    throw ReadError.unsupported
  }

  private static func textResult(_ text: String) throws -> Result {
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ReadError.empty }
    return Result(text: text, pagesRead: 1, totalPages: 1, usedOCR: false)
  }

  private static func readPDF(_ url: URL) async throws -> Result {
    guard let doc = PDFDocument(url: url) else { throw ReadError.unreadable }
    let total = doc.pageCount
    let count = min(total, maxPages)
    var pages: [String] = []
    var usedOCR = false
    for i in 0..<count {
      guard let page = doc.page(at: i) else { continue }
      let layer = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      // A real text layer has plenty of letters; scans have none (or a few stray characters).
      if layer.filter(\.isLetter).count >= 20 {
        pages.append(splitMergedRows(layer))
      } else {
        usedOCR = true
        let image = render(page)
        pages.append(try await LetterReader.text(from: image))
      }
    }
    let text = pages.joined(separator: "\n\n")
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ReadError.empty }
    return Result(text: text, pagesRead: count, totalPages: total, usedOCR: usedOCR)
  }

  /// PDF text layers often run table rows together: "Glucose 142 mg/dL (70-99) H Creatinine 1.48 …".
  /// Start a new line after each "(range) [flag]" that is followed by another test name.
  static func splitMergedRows(_ text: String) -> String {
    let pattern = #"(\(\s*(?:[<>]=?|[≤≥])?\s*-?[\d.,]+(?:\s*(?:-|–|to)\s*-?[\d.,]+)?\s*\))(\s+(?:HH|LL|H|L|A|\*))?\s+(?=[A-Za-z]{2})"#
    return text.replacingOccurrences(of: pattern, with: "$1$2\n", options: .regularExpression)
  }

  /// Renders a PDF page at ~2x so Vision can read small print.
  private static func render(_ page: PDFPage) -> UIImage {
    let bounds = page.bounds(for: .mediaBox)
    let scale: CGFloat = min(2.5, 2400 / max(bounds.width, bounds.height, 1))
    let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
      UIColor.white.setFill()
      ctx.fill(CGRect(origin: .zero, size: size))
      ctx.cgContext.translateBy(x: 0, y: size.height)
      ctx.cgContext.scaleBy(x: scale, y: -scale)
      page.draw(with: .mediaBox, to: ctx.cgContext)
    }
  }
}
