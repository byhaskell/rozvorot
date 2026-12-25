# Rozvorot

Застосунок для macOS, у якому англомовну PDF-книгу зручно читати українською: ліворуч сторінка оригіналу, праворуч її переклад.

*A macOS reader for PDF books: the original page on the left, its Ukrainian translation on the right. Pages are translated one at a time, on request, through your local Claude Code.*

**[Завантажити для Apple Silicon](https://github.com/byhaskell/rozvorot/releases/latest/download/Rozvorot-mac-arm64.dmg)** або [для Mac з Intel](https://github.com/byhaskell/rozvorot/releases/latest/download/Rozvorot-mac-x64.dmg). [Сторінка застосунку](https://byhaskell.github.io/rozvorot/)

![Вікно Rozvorot: оригінал і переклад поруч](site/app.png)

## Можливості

- **Переклад лише за кнопкою.** Одне натискання запускає Claude Code один раз для однієї сторінки. Гортання, додавання книг і запуск застосунку його не викликають.
- **Готове зберігається.** Перекладена сторінка лишається на диску, для кожної книги видно, скільки вже перекладено.
- **Структура сторінки.** Заголовки, списки, код, таблиці й виділення збережено, рисунки показано з перекладеними підписами.
- **Цілі речення.** Речення, розірване між сторінками, перекладається повністю там, де починається.
- **Видалення в Кошик.** Книгу разом із перекладами можна прибрати хрестиком біля назви, а за потреби повернути з Кошика.
- Перехід за номером сторінки, розмір шрифту, темна тема; книга відкривається там, де ви зупинилися.

## Що потрібно

- macOS 15 або новіша. Перевірено на macOS 26 і 27 з Apple Silicon.
- [Claude Code](https://code.claude.com/docs) з виконаним входом. Команда `claude` має бути в `PATH`, який задає `~/.zprofile`.

Власного входу чи API-ключа застосунок не має: він викликає ваш Claude Code, тому переклади витрачають ваші ліміти.

## Встановлення

1. Завантажте файл для [Apple Silicon](https://github.com/byhaskell/rozvorot/releases/latest/download/Rozvorot-mac-arm64.dmg) або [Intel](https://github.com/byhaskell/rozvorot/releases/latest/download/Rozvorot-mac-x64.dmg), відкрийте його й перетягніть застосунок у «Програми».
2. Відкрийте його. Перший запуск macOS заблокує, бо Apple застосунок не перевіряла. Якщо довіряєте йому, натисніть «Все одно відкрити» в Системних параметрах, розділ «Приватність і безпека».

### Зібрати самостійно

Потрібні Command Line Tools (`xcode-select --install`), повний Xcode не потрібен.

```sh
git clone https://github.com/byhaskell/rozvorot.git
cd rozvorot
./build.sh
open build
```

Перетягніть `Rozvorot.app` до «Програм».

## Терміни книги

Щоб терміни перекладалися однаково, покладіть у папку книги файл `terms.md`:

```
| Англійською | Українською |
|---|---|
| node | вузол |
| storage engine | рушій зберігання |
```

Папки книг лежать у `~/Library/Application Support/Rozvorot`. У кожній є копія PDF і переклади сторінок у HTML.

## Приватність

Книги й переклади зберігаються лише на вашому Mac. Після натискання «Перекласти» Claude отримує зображення й текст сторінки, текст двох сусідніх сторінок і ваші терміни. Claude запускається без інструментів, тож не має доступу до файлів і команд.

## Розробка

```sh
./dmg.sh           # DMG для Apple Silicon та Intel у build/
./test.sh          # усі тести
./test.sh core     # бібліотека, PDF, запуск Claude Code
./test.sh window   # вікно читання
```

Щоб випустити нову версію, додайте її розділ угорі `CHANGELOG.md`, відправте зміни в `main` і створіть тег:

```sh
git tag v1.0.1
git push origin v1.0.1
```

GitHub Actions прожене тести, збере обидва DMG та опублікує реліз. Перевірити, що файл зібрано саме з цього коду: `gh attestation verify Rozvorot-mac-arm64.dmg --repo byhaskell/rozvorot`.

Тести використовують підставну команду замість `claude` і лімітів не витрачають. Модель та інструкцію для перекладу задано в `Sources/Prompt.swift`.

## Обмеження

- Перекладає лише українською.
- PDF із паролем не підтримуються.
- Частково завантажений PDF може додатися без попередження.

Перекладайте книги, на які маєте право, і не поширюйте переклади без дозволу правовласника.

Проєкт не пов'язаний з Anthropic.

## Ліцензія

[MIT](LICENSE)
