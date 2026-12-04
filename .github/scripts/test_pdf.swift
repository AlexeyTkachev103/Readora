import Foundation
import PDFKit
import CoreGraphics
import CoreText

@main
struct PDFExtractionTests {
  static func pdf(_ pages: [String]) -> Data {
    let data = NSMutableData()
    let consumer = CGDataConsumer(data: data)!
    var bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
    let context = CGContext(consumer: consumer, mediaBox: &bounds, nil)!
    for text in pages {
      context.beginPDFPage(nil)
      let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 14, nil)
      ]
      let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
      context.textPosition = CGPoint(x: 40, y: 720)
      CTLineDraw(line, context)
      context.endPDFPage()
    }
    context.closePDF()
    return data as Data
  }

  static func expectFailure(_ expected: PDFTextFailure, _ action: () throws -> String) {
    do {
      _ = try action()
      fatalError("Expected \(expected)")
    } catch let error as PDFTextFailure {
      precondition(error == expected, "Expected \(expected), got \(error)")
    } catch {
      fatalError("Unexpected error: \(error)")
    }
  }

  static func main() throws {
    let fixture = pdf(["First page.", "Привет мир.", "", "Last page."])
    let text = try PDFTextExtractor.extract(fixture)
    precondition(text.contains("First page."))
    precondition(text.contains("Привет мир."))
    precondition(text.contains("Last page."))
    precondition(text.range(of: "First")!.lowerBound < text.range(of: "Last")!.lowerBound)
    precondition(text.contains("\n\n"))
    expectFailure(.invalid) { try PDFTextExtractor.extract(Data("not a PDF".utf8)) }
    expectFailure(.empty) { try PDFTextExtractor.extract(pdf([""])) }
    expectFailure(.too_large) { try PDFTextExtractor.extract(fixture, maxTextBytes: 5) }
    expectFailure(.too_large) { try PDFTextExtractor.extract(fixture, maxFileBytes: 5) }
    let document = PDFDocument(data: fixture)!
    let locked = document.dataRepresentation(options: [PDFDocumentWriteOption.userPasswordOption.rawValue: "test-password", PDFDocumentWriteOption.ownerPasswordOption.rawValue: "test-owner"])!
    precondition(PDFDocument(data: locked)!.isLocked)
    expectFailure(.locked) { try PDFTextExtractor.extract(locked) }
    print("6 native PDFKit checks passed (Unicode, page order, blank, corrupt, size limits, encrypted).")
  }
}
