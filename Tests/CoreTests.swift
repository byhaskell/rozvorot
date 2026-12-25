import AppKit
import PDFKit

@main struct CoreTests {
  static func main() {
    libraryKeepsBooks()
    libraryKeepsTranslations()
    libraryRejectsUnreadablePDF()
    libraryRemovesBook()
    readerReadsPages()
    readerRotatesPages()
    parsesClaudeOutput()
    translatesPage()
    reportsFailures()
    stopsTranslation()
    finish()
  }

  static func libraryKeepsBooks() {
    let folder = temporaryFolder(), root = folder.appendingPathComponent("library")
    let source = folder.appendingPathComponent("Моя книга.pdf")
    makePDF(source, pages: ["Page 1", "Page 2", "Page 3"])
    check(try! Library(root: root).books().isEmpty, "нова бібліотека порожня")

    let book = try! Library(root: root).add(pdf: source)
    check(book.title == "Моя книга" && book.pageCount == 3 && book.lastPage == 1, "дані доданої книги", "\(book)")

    try! FileManager.default.removeItem(at: source)
    let reopened = Library(root: root)
    check(try! reopened.books().map { $0.id } == [book.id], "книга лишається після перезапуску")
    check(try! PageReader(pdf: reopened.pdf(book.id)).pageCount == 3, "копія PDF не залежить від джерела")

    try! reopened.setLastPage(3, book: book.id)
    check(try! Library(root: root).books()[0].lastPage == 3, "остання сторінка зберігається")

    makePDF(source, pages: ["x"])
    let renamed = folder.appendingPathComponent("Абетка.pdf")
    try! FileManager.default.moveItem(at: source, to: renamed)
    _ = try! reopened.add(pdf: renamed)
    check(try! reopened.books().map { $0.title } == ["Абетка", "Моя книга"], "книги за назвою")
  }

  static func libraryKeepsTranslations() {
    let folder = temporaryFolder(), root = folder.appendingPathComponent("library")
    let source = folder.appendingPathComponent("a.pdf")
    makePDF(source, pages: ["1", "2", "3"])
    let library = Library(root: root)
    let id = try! library.add(pdf: source).id
    check(try! library.translatedCount(id) == 0, "спершу нічого не перекладено")

    try! library.save("<p>старий</p>", book: id, page: 2)
    try! library.save("<p>новий</p>", book: id, page: 2)
    check(try! Library(root: root).translatedCount(id) == 1, "повторний переклад не збільшує рахунок")
    check(try! Library(root: root).translations(id) == [2: "<p>новий</p>"], "переклад зберігається")

    check(library.terms(id) == nil, "терміни необов'язкові")
    try! "| node | вузол |".write(to: root.appendingPathComponent("\(id)/terms.md"), atomically: true, encoding: .utf8)
    check(library.terms(id) == "| node | вузол |", "терміни читаються з terms.md")
  }

  static func libraryRejectsUnreadablePDF() {
    let folder = temporaryFolder()
    let library = Library(root: folder.appendingPathComponent("library"))
    let broken = folder.appendingPathComponent("broken.pdf"), locked = folder.appendingPathComponent("locked.pdf")
    try! "не pdf".write(to: broken, atomically: true, encoding: .utf8)
    makePDF(locked, pages: ["secret"], password: "1234")

    check(errorText { _ = try library.add(pdf: broken) }?.contains("Не вдалося відкрити") == true, "пошкоджений PDF: помилка")
    check(errorText { _ = try library.add(pdf: locked) }?.contains("пароль") == true, "PDF з паролем: помилка")
    check(try! library.books().isEmpty, "невдале додавання не лишає книги")
  }

  static func libraryRemovesBook() {
    let folder = temporaryFolder(), root = folder.appendingPathComponent("library")
    let source = folder.appendingPathComponent("a.pdf")
    makePDF(source, pages: ["1"])
    var trashed: [URL] = []
    let library = Library(root: root, trash: { trashed.append($0); try FileManager.default.removeItem(at: $0) })
    let removed = try! library.add(pdf: source), kept = try! library.add(pdf: source)
    try! library.remove(removed.id)
    check(try! library.books().map { $0.id } == [kept.id], "видалено лише обрану книгу")
    check(trashed.map(\.lastPathComponent) == [removed.id], "книга йде в Кошик цілою папкою", "\(trashed)")

    let failing = Library(root: root, trash: { _ in throw AppError(message: "немає доступу") })
    check(errorText { try failing.remove(kept.id) } == "немає доступу", "помилка видалення")
    check(try! failing.books().count == 1, "після помилки книга лишається")
  }

  static func readerReadsPages() {
    let source = temporaryFolder().appendingPathComponent("a.pdf")
    makePDF(source, pages: ["Page 1", "Page 2", "Page 3"])
    let reader = try! PageReader(pdf: source)
    check(reader.text(2).contains("Page 2"), "текст сторінки")
    check(reader.text(0) == "" && reader.text(4) == "", "поза межами книги тексту немає")
    check(reader.size(1) == CGSize(width: 300, height: 400), "розмір сторінки")

    let image = NSBitmapImageRep(data: reader.png(2, scale: 2))!
    check(image.pixelsWide == 600 && image.pixelsHigh == 800, "розмір PNG", "\(image.pixelsWide)×\(image.pixelsHigh)")
    check(image.colorAt(x: 5, y: 5)!.brightnessComponent > 0.99, "тло PNG біле")
    let hasInk = (80..<200).contains { x in (150..<200).contains { y in image.colorAt(x: x, y: y)!.brightnessComponent < 0.3 } }
    check(hasInk, "текст намальовано у верхній частині")
  }

  static func readerRotatesPages() {
    let folder = temporaryFolder(), source = folder.appendingPathComponent("a.pdf"), rotated = folder.appendingPathComponent("b.pdf")
    makePDF(source, pages: ["Page 1"])
    let document = PDFDocument(url: source)!
    document.page(at: 0)!.rotation = 90
    document.write(to: rotated)

    let reader = try! PageReader(pdf: rotated)
    check(reader.size(1) == CGSize(width: 400, height: 300), "розмір поверненої сторінки", "\(reader.size(1))")
    let image = NSBitmapImageRep(data: reader.png(1, scale: 1))!
    let ink = (0..<400).filter { x in (0..<300).contains { y in image.colorAt(x: x, y: y)!.brightnessComponent < 0.3 } }
    check(ink.count > 5 && ink.min()! > 280 && ink.max()! < 340, "повернену сторінку намальовано повністю", "\(ink)")
  }

  static func parsesClaudeOutput() {
    func result(_ text: String, error: Bool = false) -> String {
      let line = try! JSONSerialization.data(withJSONObject: ["type": "result", "is_error": error, "result": text])
      return "шум\n{\"type\":\"system\"}\n" + String(decoding: line, as: UTF8.self) + "\n"
    }
    check(try! translatedHTML(from: result("<p>Так</p>")) == "<p>Так</p>", "HTML з останнього результату")
    check(try! translatedHTML(from: result("```html\n<p>Так</p>\n```")) == "<p>Так</p>", "огорожу коду знято")
    check(errorText { _ = try translatedHTML(from: result("Ліміт", error: true)) } == "Ліміт", "помилка Claude своїм текстом")
    check(errorText { _ = try translatedHTML(from: "Not logged in\n") } == "Not logged in", "вивід без JSON показано як є")
    check(errorText { _ = try translatedHTML(from: "") } == "Claude Code завершився без відповіді.", "порожній вивід")
    check(errorText { _ = try translatedHTML(from: result("Не можу допомогти.")) }?.contains("Не можу допомогти.") == true, "відповідь без HTML є помилкою")
    check(try! translatedHTML(from: result("<!--\nпочаток: A > B\n-->\n<p>Так</p>")) == "<p>Так</p>", "службовий коментар не потрапляє в переклад")
    check(errorText { _ = try translatedHTML(from: result("<!-- x -->Не можу.")) } != nil, "коментар не маскує відповідь без HTML")
    check((try? translatedHTML(from: result("<!-- x -->\n```html\n<p>Так</p>\n```"))) == "<p>Так</p>", "огорожа після коментаря")
    check((try? translatedHTML(from: result("<!--\nstart: a --> b\n-->\n<p>Так</p>"))) == "<p>Так</p>", "стрілка з коду книги в коментарі")
    check(errorText { _ = try translatedHTML(from: result("<!-- x\n<p>Так</p>")) } != nil, "незакритий коментар є помилкою")
    check(errorText { _ = try translatedHTML(from: result("<unable to read the page>")) } != nil, "невідомий тег є помилкою")

    let figures = "<figure data-box=\"100 200 600 1200\"></figure><figure data-box=\"x\"></figure>"
    check(relativeFigures(in: figures, imageSize: CGSize(width: 1000, height: 2000))
      == "<figure data-box=\"0.1 0.1 0.5 0.5\"></figure><figure data-box=\"x\"></figure>", "межі рисунка в частках сторінки", relativeFigures(in: figures, imageSize: CGSize(width: 1000, height: 2000)))

    let source = temporaryFolder().appendingPathComponent("a.pdf")
    makePDF(source, pages: ["Page 1", "Page 2", "Page 3"])
    let request = TranslationRequest(reader: try! PageReader(pdf: source), page: 2, terms: nil)
    let image = NSBitmapImageRep(data: request.png)!
    check(request.imageSize == CGSize(width: image.pixelsWide, height: image.pixelsHigh), "розмір зображення для Claude")
    check(image.pixelsWide * image.pixelsHigh <= 1_150_000 && image.pixelsHigh > 1100, "зображення не доведеться зменшувати", "\(request.imageSize)")
    check(request.previousText.contains("Page 1") && request.text.contains("Page 2") && request.nextText.contains("Page 3"), "сусідні сторінки як контекст")
  }

  static let log: URL = {
    let url = temporaryFolder().appendingPathComponent("log")
    setenv("FAKE_LOG", url.path, 1)
    return url
  }()
  static let fake = FileManager.default.currentDirectoryPath + "/Tests/fake-claude.sh"

  static func request(_ text: String) -> TranslationRequest {
    TranslationRequest(png: Data("PNG".utf8), imageSize: CGSize(width: 10, height: 10), text: text, previousText: "попередня", nextText: "наступна", terms: "| node | вузол |")
  }

  static func translate(_ text: String, with translator: Translator, during: () -> Void = {}) -> Result<String?, Error> {
    var result: Result<String?, Error>?
    translator.translate(request(text), key: "k") { result = $0 }
    during()
    let deadline = Date(timeIntervalSinceNow: 10)
    while result == nil && Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
    return result ?? .failure(AppError(message: "немає відповіді за 10 с"))
  }

  static func translatesPage() {
    let before = lines(log).count
    let result = translate("поточна", with: Translator(claude: fake))
    check((try? result.get()) == "<p>Переклад</p>", "переклад сторінки", "\(result)")
    check(lines(log).count == before + 1, "одне натискання запускає Claude один раз")
    check(lines(log).last?.contains("--safe-mode") == true && lines(log).last?.contains("--tools  ") == true, "Claude без інструментів і налаштувань")
    check(lines(log).last?.hasPrefix("retries=0 ") == true, "Claude Code не повторює запити сам")

    let input = lines(log.appendingPathExtension("input"))
    let message = input.first.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }?["message"] as? [String: Any]
    let content = message?["content"] as? [[String: Any]] ?? []
    let source = content.first?["source"] as? [String: String]
    let text = content.last?["text"] as? String ?? ""
    check(source?["data"] == Data("PNG".utf8).base64EncodedString(), "Claude отримує зображення")
    check(["<page>\nпоточна\n</page>", "попередня", "наступна", "| node | вузол |"].allSatisfy(text.contains), "Claude отримує тексти й терміни", text)
  }

  static func reportsFailures() {
    let before = lines(log).count
    let failed = translate("FAIL", with: Translator(claude: fake))
    check(errorText { _ = try failed.get() } == "Usage limit reached", "помилка ліміту")
    check(lines(log).count == before + 1, "після помилки повтору немає")

    let missing = translate("x", with: Translator(claude: "/nonexistent/claude"))
    check(errorText { _ = try missing.get() }?.contains("Claude Code не знайдено") == true, "Claude Code не встановлено", "\(missing)")
  }

  static func stopsTranslation() {
    let translator = Translator(claude: fake), started = Date()
    let result = translate("SLOW", with: translator) {
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
      translator.stop("k")
    }
    check((try? result.get()) == .some(nil) && Date().timeIntervalSince(started) < 3, "зупинка перекладу", "\(result)")
    let next = translate("поточна", with: translator)
    check((try? next.get()) == "<p>Переклад</p>", "після зупинки можна перекласти знову")

    let quitting = translate("SLOW", with: translator) {
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
      let requests = try! FileManager.default.contentsOfDirectory(atPath: NSTemporaryDirectory()).filter { $0.hasPrefix("rozvorot-") && $0.hasSuffix(".jsonl") }
      check(requests.isEmpty, "запит не лишається на диску", "\(requests)")
      translator.stopAll()
    }
    check((try? quitting.get()) == .some(nil), "вихід зупиняє переклади", "\(quitting)")
  }
}
