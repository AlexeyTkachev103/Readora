import Foundation
import PDFKit

enum PDFTextFailure: String, Error {
  case invalid, locked, empty, too_large
}

struct PDFTextExtractor {
  static func extract(
    _ data: Data,
    maxTextBytes: Int = 10 * 1024 * 1024,
    maxFileBytes: Int = 50 * 1024 * 1024
  ) throws -> String {
    guard data.count <= maxFileBytes else { throw PDFTextFailure.too_large }
    guard let document = PDFDocument(data: data) else { throw PDFTextFailure.invalid }
    guard !document.isLocked, document.allowsCopying else { throw PDFTextFailure.locked }
    guard document.pageCount <= 5000 else { throw PDFTextFailure.too_large }
    var pages: [String] = []
    var textBytes = 0
    for index in 0..<document.pageCount {
      let text = autoreleasepool {
        document.page(at: index)?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      }
      if text.isEmpty { continue }
      textBytes += text.utf8.count + (pages.isEmpty ? 0 : 2)
      guard textBytes <= maxTextBytes else { throw PDFTextFailure.too_large }
      pages.append(text)
    }
    guard !pages.isEmpty else { throw PDFTextFailure.empty }
    return pages.joined(separator: "\n\n")
  }
}
