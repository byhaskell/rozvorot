import AppKit

// Більше зображення API зменшує сам, і координати рисунків перестають збігатися
private let maxImagePixels = 1_150_000.0, maxImageSide = 1568.0

struct TranslationRequest {
  let png: Data
  let imageSize: CGSize
  let text, previousText, nextText: String
  let terms: String?
}

final class Translator {
  private let claude: String
  private(set) var running: [String: Process] = [:]

  init(claude: String = "claude") { self.claude = claude }

  func translate(_ request: TranslationRequest, key: String, completion: @escaping (Result<String?, Error>) -> Void) {
    let folder = FileManager.default.temporaryDirectory
    let input = folder.appendingPathComponent("rozvorot-\(UUID().uuidString).jsonl")
    let process = Process(), output = Pipe()
    // Відкритий процесом файл читається й після видалення, тож сторінка книги не лишається на диску
    defer { try? FileManager.default.removeItem(at: input) }
    do {
      try request.message().write(to: input)
      // Застосунок із Finder не має PATH термінала, тому claude шукає login shell
      process.executableURL = URL(fileURLWithPath: "/bin/zsh")
      process.arguments = ["-lc", "exec \"$0\" \"$@\"", claude] + arguments
      process.environment = ProcessInfo.processInfo.environment.merging(["CLAUDE_CODE_MAX_RETRIES": "0"]) { $1 }
      process.currentDirectoryURL = folder
      process.standardInput = try FileHandle(forReadingFrom: input)
      process.standardOutput = output
      process.standardError = output
      try process.run()
    } catch {
      return completion(.failure(error))
    }
    running[key] = process

    DispatchQueue.global().async {
      let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
      process.waitUntilExit()
      DispatchQueue.main.async {
        guard self.running[key] === process else { return completion(.success(nil)) }
        self.running[key] = nil
        completion(Result {
          guard process.terminationStatus != 127 else {
            throw AppError(message: "Claude Code не знайдено. Встановіть його та увійдіть командою claude у терміналі.")
          }
          return relativeFigures(in: try translatedHTML(from: text), imageSize: request.imageSize)
        })
      }
    }
  }

  func stop(_ key: String) { running.removeValue(forKey: key)?.terminate() }

  func stopAll(prefix: String = "") { running.keys.filter { $0.hasPrefix(prefix) }.forEach(stop) }

  private var arguments: [String] {
    ["-p", "--safe-mode", "--no-session-persistence", "--strict-mcp-config", "--tools", "", "--model", model,
     "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--system-prompt", systemPrompt]
  }
}

extension TranslationRequest {
  init(reader: PageReader, page: Int, terms: String?) {
    let size = reader.size(page)
    let scale = min(maxImageSide / max(size.width, size.height), (maxImagePixels / (size.width * size.height)).squareRoot())
    // Округлення вгору не має вивести зображення за межу
    let png = reader.png(page, scale: scale * 0.999), image = NSBitmapImageRep(data: png)!
    self.init(
      png: png, imageSize: CGSize(width: image.pixelsWide, height: image.pixelsHigh), text: reader.text(page),
      previousText: reader.text(page - 1), nextText: reader.text(page + 1), terms: terms)
  }

  fileprivate func message() throws -> Data {
    var text = "<previous_page>\n\(previousText)\n</previous_page>\n<page>\n\(self.text)\n</page>\n<next_page>\n\(nextText)\n</next_page>"
    text += "\n<image_size>\(Int(imageSize.width)) \(Int(imageSize.height))</image_size>"
    if let terms { text += "\n<terms>\n\(terms)\n</terms>" }
    let image = ["type": "base64", "media_type": "image/png", "data": png.base64EncodedString()]
    let content: [[String: Any]] = [["type": "image", "source": image], ["type": "text", "text": text]]
    return try JSONSerialization.data(withJSONObject: ["type": "user", "message": ["role": "user", "content": content]]) + Data("\n".utf8)
  }
}

func translatedHTML(from output: String) throws -> String {
  let lines = output.split(separator: "\n")
  let events = lines.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
  guard let result = events.last(where: { $0["type"] as? String == "result" }) else {
    let text = lines.filter { !$0.hasPrefix("{") }.joined(separator: "\n")
    throw AppError(message: text.isEmpty ? "Claude Code завершився без відповіді." : text)
  }
  let text = (result["result"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
  guard result["is_error"] as? Bool != true else {
    throw AppError(message: text.isEmpty ? "Claude Code повернув помилку без пояснення." : text)
  }
  // Коментар з уривками книги може сам містити «-->», тому він закінчується аж перед першим тегом перекладу
  let html = text
    .replacing(#/^(```(html)?\s*)?<!--(?s:.*?)-->\s*(?=(```(html)?\s*)?<\w)/#, with: "")
    .replacing(#/^```(html)?\s*|\s*```$/#, with: "")
  guard html.contains(#/^<(h[1-6]|p|ul|ol|pre|table|blockquote|figure|div|section|em|strong|code|a)\b/#) else { throw AppError(message: "Claude відповів без перекладу: \(html)") }
  return html
}

// Claude дає межі як «ліво верх право низ» у пікселях, інтерфейс чекає «x y ширина висота» у частках
func relativeFigures(in html: String, imageSize: CGSize) -> String {
  html.replacing(#/data-box="(\d+) (\d+) (\d+) (\d+)"/#) { match in
    let (_, left, top, right, bottom) = match.output
    let x = Double(left)! / imageSize.width, y = Double(top)! / imageSize.height
    let box = [x, y, Double(right)! / imageSize.width - x, Double(bottom)! / imageSize.height - y]
    return "data-box=\"\(box.map { String(format: "%g", $0) }.joined(separator: " "))\""
  }
}
