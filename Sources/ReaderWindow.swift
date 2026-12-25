import AppKit
import UniformTypeIdentifiers
import WebKit

private let displayWidth: CGFloat = 1600

final class ReaderWindow: NSObject {
  let window = NSWindow(
    contentRect: CGRect(x: 0, y: 0, width: 1280, height: 820),
    styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
  private(set) var webView: WKWebView!
  let translator: Translator
  var openLink: (URL) -> Void = { NSWorkspace.shared.open($0) }

  private let library: Library
  private let web: URL
  private var readers: [String: PageReader] = [:]
  // PDFDocument не потокобезпечний: сторінки читаються лише в цій черзі
  private let pdfQueue = DispatchQueue(label: "pdf")
  private var activeTasks: Set<ObjectIdentifier> = []

  init(library: Library, translator: Translator, web: URL) {
    self.library = library
    self.translator = translator
    self.web = web
    super.init()

    let configuration = WKWebViewConfiguration()
    configuration.setURLSchemeHandler(self, forURLScheme: "app")
    configuration.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "app")
    webView = WKWebView(frame: .zero, configuration: configuration)
    webView.navigationDelegate = self

    window.isReleasedWhenClosed = false
    window.title = "Rozvorot"
    window.minSize = CGSize(width: 900, height: 500)
    window.contentView = webView
    webView.load(URLRequest(url: URL(string: "app://local/index.html")!))
  }

  private func reader(_ book: String) throws -> PageReader {
    if let reader = readers[book] { return reader }
    let reader = try PageReader(pdf: library.pdf(book))
    readers[book] = reader
    return reader
  }
}

// MARK: Команди з JavaScript

extension ReaderWindow: WKScriptMessageHandlerWithReply {
  func userContentController(
    _ controller: WKUserContentController, didReceive message: WKScriptMessage,
    replyHandler reply: @escaping (Any?, String?) -> Void
  ) {
    let body = message.body as! [String: Any]
    let book = body["book"] as? String ?? "", page = body["page"] as? Int ?? 0
    do {
      switch body["name"] as! String {
      case "books": reply(try library.books().map(summary), nil)
      case "add": chooseBook(reply)
      case "open": reply(try contents(book), nil)
      case "translate": try translate(book, page, reply)
      case "stop":
        translator.stop("\(book)/\(page)")
        reply(NSNull(), nil)
      case "remove":
        try library.remove(book)
        translator.stopAll(prefix: "\(book)/")
        readers[book] = nil
        reply(NSNull(), nil)
      case "setLastPage":
        try library.setLastPage(page, book: book)
        reply(NSNull(), nil)
      case let name: reply(nil, "Невідома команда: \(name)")
      }
    } catch {
      reply(nil, error.localizedDescription)
    }
  }

  private func summary(_ book: Book) throws -> [String: Any] {
    ["id": book.id, "title": book.title, "pageCount": book.pageCount, "lastPage": book.lastPage,
     "translated": try library.translatedCount(book.id)]
  }

  private func contents(_ book: String) throws -> [String: Any] {
    let reader = try reader(book)
    let sizes = pdfQueue.sync { (1...reader.pageCount).map(reader.size) }
    let translations = try library.translations(book).map { (String($0), $1) }
    return ["sizes": sizes.map { [$0.width, $0.height] }, "translations": Dictionary(uniqueKeysWithValues: translations)]
  }

  private func chooseBook(_ reply: @escaping (Any?, String?) -> Void) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.pdf]
    panel.beginSheetModal(for: window) { response in
      guard response == .OK else { return reply(NSNull(), nil) }
      do { reply(try self.summary(self.library.add(pdf: panel.url!)), nil) } catch { reply(nil, error.localizedDescription) }
    }
  }

  private func translate(_ book: String, _ page: Int, _ reply: @escaping (Any?, String?) -> Void) throws {
    let reader = try reader(book), terms = library.terms(book)
    let request = pdfQueue.sync { TranslationRequest(reader: reader, page: page, terms: terms) }
    translator.translate(request, key: "\(book)/\(page)") { result in
      do {
        guard let html = try result.get() else { return reply(NSNull(), nil) }
        try self.library.save(html, book: book, page: page)
        reply(html, nil)
      } catch {
        reply(nil, error.localizedDescription)
      }
    }
  }
}

// MARK: Файли інтерфейсу та зображення сторінок

extension ReaderWindow: WKURLSchemeHandler {
  func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
    let id = ObjectIdentifier(task), url = task.request.url!
    activeTasks.insert(id)
    let path = url.pathComponents.dropFirst()
    guard path.first == "page", path.count == 3, let page = Int(url.deletingPathExtension().lastPathComponent),
      let reader = try? reader(path[2]), (1...reader.pageCount).contains(page)
    else {
      let file = web.appendingPathComponent(url.lastPathComponent)
      return finish(task, id, (try? Data(contentsOf: file)) ?? Data(), UTType(filenameExtension: file.pathExtension)?.preferredMIMEType)
    }
    pdfQueue.async {
      let png = reader.png(page, scale: displayWidth / reader.size(page).width)
      DispatchQueue.main.async { self.finish(task, id, png, "image/png") }
    }
  }

  func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) { activeTasks.remove(ObjectIdentifier(task)) }

  private func finish(_ task: WKURLSchemeTask, _ id: ObjectIdentifier, _ data: Data, _ type: String?) {
    guard activeTasks.remove(id) != nil else { return }
    task.didReceive(URLResponse(url: task.request.url!, mimeType: type, expectedContentLength: data.count, textEncodingName: "utf-8"))
    task.didReceive(data)
    task.didFinish()
  }
}

// MARK: Посилання

extension ReaderWindow: WKNavigationDelegate {
  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    let url = action.request.url!
    if action.navigationType == .linkActivated, ["http", "https"].contains(url.scheme) { openLink(url) }
    // Перезавантаження стерло б стан запущених перекладів
    let isFirstLoad = url.absoluteString == "app://local/index.html" && action.navigationType != .reload
    decisionHandler(isFirstLoad ? .allow : .cancel)
  }
}
