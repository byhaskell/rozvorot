import AppKit

@main final class AppDelegate: NSObject, NSApplicationDelegate {
  private var reader: ReaderWindow!

  static func main() {
    let app = NSApplication.shared, delegate = AppDelegate()
    app.delegate = delegate
    app.mainMenu = menu()
    app.run()
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    // Аргументи -root і -claude підміняють дані та команду для перевірок
    let defaults = UserDefaults.standard
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    reader = ReaderWindow(
      library: Library(root: defaults.string(forKey: "root").map { URL(fileURLWithPath: $0) } ?? support.appendingPathComponent("Rozvorot")),
      translator: Translator(claude: defaults.string(forKey: "claude") ?? "claude"),
      web: Bundle.main.resourceURL!.appendingPathComponent("Web"))
    reader.window.center()
    reader.window.setFrameAutosaveName("main")
    reader.window.makeKeyAndOrderFront(nil)
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

  func applicationWillTerminate(_ notification: Notification) { reader.translator.stopAll() }

  private static func menu() -> NSMenu {
    let menu = NSMenu()
    func add(_ title: String, _ items: [(String, Selector, String)]) {
      let submenu = NSMenu(title: title)
      for (name, action, key) in items { submenu.addItem(withTitle: name, action: action, keyEquivalent: key) }
      menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = submenu
    }
    add("Rozvorot", [
      ("Сховати", #selector(NSApplication.hide), "h"), ("Завершити", #selector(NSApplication.terminate), "q"),
    ])
    add("Редагування", [
      ("Вирізати", #selector(NSText.cut), "x"), ("Скопіювати", #selector(NSText.copy(_:)), "c"),
      ("Вставити", #selector(NSText.paste), "v"), ("Вибрати все", #selector(NSText.selectAll), "a"),
    ])
    add("Вікно", [
      ("Згорнути", #selector(NSWindow.performMiniaturize), "m"), ("Закрити", #selector(NSWindow.performClose), "w"),
    ])
    return menu
  }
}
