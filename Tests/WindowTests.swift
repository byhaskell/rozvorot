import AppKit
import WebKit

@main struct WindowTests {
  static let folder = temporaryFolder()
  static let library = Library(root: folder.appendingPathComponent("library"), trash: { try FileManager.default.removeItem(at: $0) })
  static let log = folder.appendingPathComponent("log")
  static let web = URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/build/Web")
  static var reader: ReaderWindow!
  static var opened: [URL] = []

  static func main() {
    setenv("FAKE_LOG", log.path, 1)
    NSApplication.shared.setActivationPolicy(.accessory)
    let special = [5: "WAIT FAIL", 6: "SLOW", 7: "WAIT LONG", 9: "FAIL", 14: "WAIT LONG", 20: "WAIT", 22: "WAIT"]
    let first = addBook("Перша", pages: (1...40).map { "Page \($0) \(special[$0] ?? "")" })
    let second = addBook("Друга", pages: (1...10).map { "Other \($0)" })
    try! library.save("<p>Старий переклад</p>", book: first, page: 9)
    try! library.save("<script>window.hacked = 1</script><img src=\"x\" onerror=\"window.hacked = 1\"><p>Текст</p>", book: first, page: 10)
    try! library.save(figure("0.1 0.1 0.5 0.5") + figure("x"), book: first, page: 11)
    try! library.save("<p><a href=\"https://example.com/a\">посилання</a></p>", book: first, page: 12)

    openWindow()
    js("localStorage.clear()")
    reader.window.close()
    openWindow()
    readingNeverStartsClaude()
    buttonTranslatesPage()
    failureIsShown()
    translationCanBeStopped()
    repeatNeedsConfirmation()
    lateTranslationKeepsReadingPosition()
    adjacentTranslationKeepsReadingPosition()
    reloadKeepsRunningTranslation()
    pageFieldFollowsScrolling()
    translationReturnsToItsBook(first, second)
    bookMarkupIsHarmless()
    figuresAreCropped()
    fontSizeChanges()
    bookReopensWhereLeft()
    snapshots()
    bookIsRemoved(first, second)
    reader.translator.stopAll()
    finish()
  }

  static func addBook(_ title: String, pages: [String]) -> String {
    let url = folder.appendingPathComponent("\(title).pdf")
    makePDF(url, pages: pages)
    return try! library.add(pdf: url).id
  }

  static func figure(_ box: String) -> String { "<figure data-box=\"\(box)\"><figcaption>Підпис</figcaption></figure>" }

  static func openWindow() {
    reader = ReaderWindow(library: library, translator: Translator(claude: FileManager.default.currentDirectoryPath + "/Tests/fake-claude.sh"), web: web)
    reader.openLink = { opened.append($0) }
    reader.window.setFrame(CGRect(x: -5000, y: 0, width: 1280, height: 820), display: true)
    reader.window.orderFrontRegardless()
    check(wait("document.querySelectorAll('#books li').length == \((try? library.books().count) ?? -1)"), "список книг показано")
  }

  @discardableResult static func js(_ code: String) -> Any? {
    var answer: Result<Any, Error>?
    reader.webView.callAsyncJavaScript(code, arguments: [:], in: nil, in: .page) { answer = $0 }
    while answer == nil { pause(0.005) }
    if case .failure(let error) = answer { print("JS: \(code)\n\(error)") }
    return try? answer!.get()
  }

  static func pause(_ seconds: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }

  static func wait(_ condition: String) -> Bool {
    let deadline = Date(timeIntervalSinceNow: 5)
    while Date() < deadline {
      if js("return Boolean(\(condition))") as? Bool == true { return true }
      pause(0.03)
    }
    return false
  }

  static func finishTranslation() {
    let go = log.appendingPathExtension("go")
    FileManager.default.createFile(atPath: go.path, contents: nil)
    let deadline = Date(timeIntervalSinceNow: 10)
    while !reader.translator.running.isEmpty && Date() < deadline { pause(0.02) }
    try! FileManager.default.removeItem(at: go)
  }

  static func row(_ page: Int) -> String { "document.querySelector('.row[data-page=\"\(page)\"]')" }
  static func text(_ page: Int) -> String { js("return \(row(page)).querySelector('.translation').innerText") as? String ?? "" }
  static func click(_ page: Int, _ label: String) {
    js("[...\(row(page)).querySelectorAll('button')].find(b => b.textContent == '\(label)').click()")
  }
  static func openBook(_ title: String) {
    js("[...document.querySelectorAll('#books button')].find(b => b.textContent.includes('\(title)')).click()")
    _ = wait("document.querySelector('#books [aria-current]')?.textContent.includes('\(title)')")
  }
  static func go(_ page: Int) {
    js("const f = document.querySelector('#page'); f.value = \(page); f.dispatchEvent(new Event('change'))")
    _ = wait("document.querySelector('#page').value == \(page)")
  }
  static func count(_ title: String) -> String {
    js("return [...document.querySelectorAll('#books button')].find(b => b.textContent.includes('\(title)')).querySelector('.count').textContent") as? String ?? ""
  }

  static func readingNeverStartsClaude() {
    openBook("Перша")
    check(js("return document.querySelectorAll('.row').length") as? Int == 40, "рядок на кожну сторінку")
    check(wait("\(row(1)).querySelector('img').naturalWidth > 0"), "оригінал намальовано")
    let loaded = js("return [...document.querySelectorAll('.original img')].filter(i => i.naturalWidth).length") as? Int ?? 99
    check(loaded < 40, "сторінки малюються в міру гортання", "\(loaded)")

    js("document.querySelector('#next').click()")
    check(wait("document.querySelector('#page').value == 2"), "перехід уперед")
    js("document.querySelector('#previous').click()")
    check(wait("document.querySelector('#page').value == 1"), "перехід назад")
    js("document.querySelector('#pages').scrollTop = 1e9")
    check(wait("document.querySelector('#page').value == 40"), "гортання до кінця")
    go(20)
    check(abs(js("return \(row(20)).getBoundingClientRect().top - document.querySelector('#pages').getBoundingClientRect().top") as? Double ?? 99) < 2, "перехід до сторінки за номером")
    js("const f = document.querySelector('#page'); f.value = 'abc'; f.dispatchEvent(new Event('change'))")
    check(wait("document.querySelector('#page').value == 20"), "хибний номер ігнорується")
    check(lines(log).isEmpty, "читання не запускає Claude")
  }

  static func buttonTranslatesPage() {
    let before = count("Перша")
    click(20, "Перекласти")
    check(text(20).contains("Перекладаю…"), "видно, що сторінка перекладається", text(20))
    finishTranslation()
    check(wait("\(row(20)).innerText.includes('Переклад') && !\(row(20)).innerText.includes('Перекладаю')"), "переклад показано", text(20))
    check(before == "4 / 40" && wait("document.querySelector('#books [aria-current] .count').textContent == '5 / 40'"), "рахунок оновлено", "\(before) → \(count("Перша"))")
    check(lines(log).count == 1, "одне натискання — один запуск", "\(lines(log).count)")
  }

  static func failureIsShown() {
    let button = "\(row(5)).querySelector('button').getBoundingClientRect().toJSON()"
    click(5, "Перекласти")
    let stop = js("return \(button)") as? [String: Double] ?? [:]
    finishTranslation()
    check(wait("\(row(5)).innerText.includes('Usage limit reached')"), "помилку показано", text(5))
    let start = js("return \(button)") as? [String: Double] ?? [:]
    let apart = stop["right"]! <= start["left"]! || start["right"]! <= stop["left"]! || stop["bottom"]! <= start["top"]! || start["bottom"]! <= stop["top"]!
    check(apart, "запізнілий клік на «Зупинити» не запускає Claude", "\(stop) \(start)")
    check(text(5).contains("Перекласти"), "після помилки кнопка лишається")
  }

  static func translationCanBeStopped() {
    click(6, "Перекласти")
    pause(0.3)
    click(6, "Зупинити")
    check(wait("\(row(6)).querySelector('.translation').innerText.trim() == 'Перекласти'"), "зупинений переклад повертає кнопку", text(6))
  }

  static func repeatNeedsConfirmation() {
    let before = lines(log).count
    click(9, "Перекласти ще раз")
    check(wait("document.querySelector('dialog').open"), "повторний переклад просить підтвердження")
    js("document.querySelector('dialog button[value=cancel]').click()")
    pause(0.3)
    check(lines(log).count == before, "скасування не запускає Claude")

    click(9, "Перекласти ще раз")
    js("document.querySelector('dialog button[value=ok]').click()")
    check(wait("\(row(9)).innerText.includes('Usage limit reached')"), "повторний переклад запущено", text(9))
    check(text(9).contains("Старий переклад"), "невдача не стирає старий переклад", text(9))
    check(lines(log).count == before + 1, "підтвердження — один запуск")
  }

  static func lateTranslationKeepsReadingPosition() {
    let top = "\(row(20)).getBoundingClientRect().top"
    click(7, "Перекласти")
    go(20)
    js("document.querySelector('#pages').scrollTop += 100")
    let height = js("return \(row(7)).offsetHeight") as? Double ?? 0
    let before = js("return \(top)") as? Double ?? 0
    finishTranslation()
    check(wait("\(row(7)).innerText.includes('Довгий переклад')"), "довгий переклад вище показано")
    check(js("return \(row(7)).offsetHeight") as? Double ?? 0 > height + 500, "рядок вище виріс")
    let after = js("return \(top)") as? Double ?? 999
    check(abs(after - before) <= 2, "текст, який читають, не стрибає", "\(before) → \(after)")
  }

  static func adjacentTranslationKeepsReadingPosition() {
    let top = "\(row(15)).getBoundingClientRect().top"
    click(14, "Перекласти")
    go(15)
    js("document.querySelector('#pages').scrollTop -= 60")
    let before = js("return \(top)") as? Double ?? 0
    finishTranslation()
    check(wait("\(row(14)).innerText.includes('Довгий переклад')"), "переклад сусідньої сторінки показано")
    pause(0.3)
    let after = js("return \(top)") as? Double ?? 999
    check(abs(after - before) <= 2, "переклад видимої сторінки вище не зсуває текст", "\(before) → \(after)")
  }

  static func reloadKeepsRunningTranslation() {
    click(22, "Перекласти")
    reader.webView.reload()
    pause(0.5)
    check(js("return \(row(22))?.innerText.includes('Перекладаю…')") as? Bool == true, "перезавантаження не губить запущений переклад")
    finishTranslation()
    check(wait("\(row(22))?.querySelector('article')"), "переклад завершився після спроби перезавантаження")
  }

  static func pageFieldFollowsScrolling() {
    js("document.querySelector('#page').focus()")
    go(30)
    js("document.querySelector('#pages').scrollTop = \(row(35)).offsetTop")
    check(wait("document.querySelector('#page').value == 35"), "номер сторінки оновлюється після введення")
  }

  static func translationReturnsToItsBook(_ first: String, _ second: String) {
    js("[...\(row(7)).querySelectorAll('button')].find(b => b.textContent == 'Перекласти ще раз').click()")
    js("document.querySelector('dialog button[value=ok]').click()")
    openBook("Друга")
    check(text(7).trimmingCharacters(in: .whitespacesAndNewlines) == "Перекласти", "чужа книга не показує цей переклад", text(7))
    openBook("Перша")
    check(text(7).contains("Перекладаю…"), "стан перекладу переживає перемикання книг")
    openBook("Друга")
    finishTranslation()
    pause(0.3)
    check(!text(7).contains("Довгий"), "результат не з'явився в чужій книзі")
    check(try! library.translatedCount(second) == 0 && library.translations(first)[7]?.contains("Довгий") == true, "результат збережено у своїй книзі")
    openBook("Перша")
    check(!text(7).contains("Перекладаю…"), "завершений переклад видно після повернення")
  }

  static func bookMarkupIsHarmless() {
    pause(0.3)
    check(text(10).contains("Текст") && js("return typeof window.hacked") as? String == "undefined", "скрипти з перекладу не виконуються")
    js("\(row(12)).querySelector('a').click()")
    pause(0.3)
    check(opened.map(\.absoluteString) == ["https://example.com/a"], "посилання відкриває браузер", "\(opened)")
    check(js("return location.href") as? String == "app://local/index.html", "вікно не переходить за посиланням")
  }

  static func figuresAreCropped() {
    go(11)
    check(js("return \(row(11)).querySelectorAll('.crop').length") as? Int == 1, "хибні межі рисунка лишають тільки підпис")
    let ratio = js("const r = \(row(11)).querySelector('.crop').getBoundingClientRect(); return r.width / r.height") as? Double ?? 0
    check(abs(ratio - 0.75) < 0.02, "пропорції рисунка", "\(ratio)")
    check(wait("\(row(11)).querySelector('.crop img').naturalWidth > 0"), "рисунок намальовано")
    check(js("return \(row(11)).querySelectorAll('figcaption').length") as? Int == 2, "підписи збережено")
  }

  static func fontSizeChanges() {
    go(20)
    let size = "parseFloat(getComputedStyle(\(row(20)).querySelector('article')).fontSize)"
    let before = js("return \(size)") as? Double ?? 0
    js("document.querySelector('#larger').click()")
    check(js("return \(size)") as? Double ?? 0 > before, "шрифт більшає")
    check(js("return document.querySelector('#page').value") as? String == "20", "зміна шрифту не змінює сторінку")

    let top = "\(row(20)).getBoundingClientRect().top - document.querySelector('#pages').getBoundingClientRect().top"
    go(20)
    reader.window.setContentSize(CGSize(width: 950, height: 700))
    pause(0.5)
    check(js("return document.querySelector('#page').value") as? String == "20", "розмір вікна не змінює сторінку")
    check(abs(js("return \(top)") as? Double ?? 999) < 5, "сторінка лишається вгорі вікна", "\(js("return \(top)") ?? "")")
    reader.window.setContentSize(CGSize(width: 1280, height: 820))
    pause(0.3)
  }

  static func bookReopensWhereLeft() {
    go(20)
    pause(0.6)
    let size = js("return document.documentElement.style.cssText") as? String
    reader.window.close()
    openWindow()
    openBook("Перша")
    check(wait("document.querySelector('#page').value == 20"), "книга відкривається на останній сторінці")
    check(text(20).contains("Переклад"), "переклад лишається після перезапуску")
    check(js("return document.documentElement.style.cssText") as? String == size, "розмір шрифту зберігається", size ?? "")
  }

  static func clickRemove(_ title: String) {
    js("[...document.querySelectorAll('#books .remove')].find(b => b.ariaLabel == 'Видалити «\(title)»').click()")
  }

  static func bookIsRemoved(_ first: String, _ second: String) {
    openBook("Перша")
    clickRemove("Перша")
    check(js("return document.querySelector('dialog').open && document.querySelector('#question').textContent.includes('Перша')") as? Bool == true, "видалення просить підтвердження")
    js("document.querySelector('dialog button[value=cancel]').click()")
    pause(0.2)
    check(try! library.books().count == 2, "скасування не видаляє книгу")

    let before = lines(log).count
    click(6, "Перекласти")
    check(wait("\(row(6)).innerText.includes('Перекладаю…')"), "переклад перед видаленням запущено")
    pause(0.3)
    clickRemove("Перша")
    js("document.querySelector('dialog button[value=ok]').click()")
    check(wait("document.querySelectorAll('#books li').length == 1"), "книга зникає зі списку")
    check(wait("!document.querySelector('.row') && document.querySelector('header').hidden && document.querySelector('.hint')"), "видалену книгу закрито")
    pause(0.5)
    check(try! library.books().map(\.id) == [second], "видалено лише обрану книгу з диска")
    check(!FileManager.default.fileExists(atPath: library.pdf(first).deletingLastPathComponent().path), "папка видаленої книги не з'являється знову")
    check(reader.translator.running.isEmpty, "переклад видаленої книги зупинено")
    check(lines(log).count == before + 1, "видалення не запускає Claude")
    check(js("return document.querySelector('#library-error').textContent") as? String == "", "видалення без помилок", js("return document.querySelector('#library-error').textContent") as? String ?? "")

    openBook("Друга")
    clickRemove("Друга")
    js("document.querySelector('dialog button[value=ok]').click()")
    check(wait("document.querySelectorAll('#books li').length == 0"), "можна видалити останню книгу")
  }

  static func snapshots() {
    guard let path = ProcessInfo.processInfo.environment["SNAPSHOTS"] else { return }
    for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
      reader.window.appearance = NSAppearance(named: appearance)
      for page in [11, 20] {
        go(page)
        pause(0.5)
        var done = false
        reader.webView.takeSnapshot(with: nil) { image, _ in
          let png = NSBitmapImageRep(data: image!.tiffRepresentation!)!.representation(using: .png, properties: [:])!
          try! png.write(to: URL(fileURLWithPath: "\(path)/\(name)-\(page).png"))
          done = true
        }
        while !done { pause(0.02) }
      }
    }
  }
}
