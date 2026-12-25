import Foundation

struct Book: Codable {
  let id: String
  let title: String
  let pageCount: Int
  var lastPage: Int
}

struct AppError: LocalizedError {
  let message: String
  var errorDescription: String? { message }
}

final class Library {
  private let root: URL
  private let trash: (URL) throws -> Void
  private let files = FileManager.default

  init(root: URL, trash: @escaping (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) {
    self.root = root
    self.trash = trash
  }

  func books() throws -> [Book] {
    guard files.fileExists(atPath: root.path) else { return [] }
    return try files.contentsOfDirectory(atPath: root.path)
      .filter { files.fileExists(atPath: details($0).path) }
      .map(book)
      .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
  }

  func add(pdf source: URL) throws -> Book {
    let pageCount = try PageReader(pdf: source).pageCount
    let title = source.deletingPathExtension().lastPathComponent
    let book = Book(id: UUID().uuidString, title: title, pageCount: pageCount, lastPage: 1)
    try files.createDirectory(at: pages(book.id), withIntermediateDirectories: true)
    try files.copyItem(at: source, to: pdf(book.id))
    // book.json останнім: без нього недокопійована книга не потрапить у список
    try write(book)
    return book
  }

  func remove(_ id: String) throws { try trash(folder(id)) }

  func pdf(_ id: String) -> URL { folder(id).appendingPathComponent("book.pdf") }

  func terms(_ id: String) -> String? {
    try? String(contentsOf: folder(id).appendingPathComponent("terms.md"), encoding: .utf8)
  }

  func translations(_ id: String) throws -> [Int: String] {
    try Dictionary(uniqueKeysWithValues: translatedPages(id).map { ($0, try String(contentsOf: page($0, of: id), encoding: .utf8)) })
  }

  func translatedCount(_ id: String) throws -> Int { try translatedPages(id).count }

  func save(_ html: String, book id: String, page number: Int) throws {
    try html.write(to: page(number, of: id), atomically: true, encoding: .utf8)
  }

  func setLastPage(_ page: Int, book id: String) throws {
    var book = try book(id)
    book.lastPage = page
    try write(book)
  }

  private func folder(_ id: String) -> URL { root.appendingPathComponent(id) }
  private func details(_ id: String) -> URL { folder(id).appendingPathComponent("book.json") }
  private func pages(_ id: String) -> URL { folder(id).appendingPathComponent("pages") }
  private func page(_ number: Int, of id: String) -> URL {
    pages(id).appendingPathComponent(String(format: "%04d.html", number))
  }

  private func translatedPages(_ id: String) throws -> [Int] {
    try files.contentsOfDirectory(at: pages(id), includingPropertiesForKeys: nil)
      .filter { $0.pathExtension == "html" }
      .compactMap { Int($0.deletingPathExtension().lastPathComponent) }
  }

  private func book(_ id: String) throws -> Book {
    try JSONDecoder().decode(Book.self, from: Data(contentsOf: details(id)))
  }

  private func write(_ book: Book) throws {
    try JSONEncoder().encode(book).write(to: details(book.id), options: .atomic)
  }
}
