import AppKit
import PDFKit

var failures = 0

func check(_ condition: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
  print(condition ? "ok   \(name)" : "FAIL \(name) \(detail())")
  if !condition { failures += 1 }
}

func errorText(_ body: () throws -> Void) -> String? {
  do { try body(); return nil } catch { return error.localizedDescription }
}

func finish() -> Never {
  print(failures == 0 ? "PASSED" : "FAILED: \(failures)")
  exit(failures == 0 ? 0 : 1)
}

func temporaryFolder() -> URL {
  let url = FileManager.default.temporaryDirectory.appendingPathComponent("rozvorot-tests-\(UUID().uuidString)")
  try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  return url
}

func makePDF(_ url: URL, pages: [String], password: String? = nil) {
  var box = CGRect(x: 0, y: 0, width: 300, height: 400)
  let options = password.map { [kCGPDFContextUserPassword: $0, kCGPDFContextOwnerPassword: $0] as CFDictionary }
  let context = CGContext(url as CFURL, mediaBox: &box, options)!
  for text in pages {
    context.beginPDFPage(nil)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 20)]).draw(at: CGPoint(x: 40, y: 300))
    context.endPDFPage()
  }
  context.closePDF()
}

func lines(_ url: URL) -> [String] {
  ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
}
