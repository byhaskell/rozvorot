import AppKit
import PDFKit

final class PageReader {
  private let document: PDFDocument

  init(pdf: URL) throws {
    guard let document = PDFDocument(url: pdf) else {
      throw AppError(message: "Не вдалося відкрити «\(pdf.lastPathComponent)»: файл пошкоджений або це не PDF.")
    }
    guard !document.isLocked else {
      throw AppError(message: "«\(pdf.lastPathComponent)» захищено: потрібен пароль. Додайте PDF без пароля.")
    }
    self.document = document
  }

  var pageCount: Int { document.pageCount }

  func size(_ page: Int) -> CGSize {
    let page = document.page(at: page - 1)!
    let size = page.bounds(for: .cropBox).size
    return page.rotation % 180 == 0 ? size : CGSize(width: size.height, height: size.width)
  }

  func text(_ page: Int) -> String {
    guard (1...pageCount).contains(page) else { return "" }
    return document.page(at: page - 1)!.string ?? ""
  }

  func png(_ page: Int, scale: CGFloat) -> Data {
    let size = size(page)
    let width = Int((size.width * scale).rounded()), height = Int((size.height * scale).rounded())
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
    context.setFillColor(.white)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.scaleBy(x: scale, y: scale)
    document.page(at: page - 1)!.draw(with: .cropBox, to: context)
    return bitmap.representation(using: .png, properties: [:])!
  }
}
