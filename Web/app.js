const $ = selector => document.querySelector(selector)
const pages = $('#pages')
const call = (name, body = {}) => webkit.messageHandlers.app.postMessage({ name, ...body })
const message = error => error?.message ?? String(error)

// 'книга/сторінка' → { pending } або { error }; живе окремо від рядків, щоб пережити перемикання книг
const jobs = new Map()
let book = null
let position = { page: 1, offset: 0, height: 1 }
let layoutWidth = 0
let saveTimer

function element(tag, properties = {}, ...children) {
  const node = Object.assign(document.createElement(tag), properties)
  node.append(...children)
  return node
}

// Книги

async function showBooks() {
  const books = await call('books')
  $('#books').replaceChildren(...books.map(item => {
    const button = element('button', { onclick: () => openBook(item) }, item.title,
      element('span', { className: 'count' }, `${item.translated} / ${item.pageCount}`))
    if (item.id === book?.id) button.setAttribute('aria-current', 'true')
    const remove = element('button', { className: 'remove', ariaLabel: `Видалити «${item.title}»`, title: 'Видалити книгу', onclick: () => confirmRemoval(item) }, '×')
    return element('li', {}, button, remove)
  }))
}

async function addBook() {
  $('#library-error').textContent = ''
  try {
    const added = await call('add')
    if (added) await openBook(added)
  } catch (error) {
    $('#library-error').textContent = message(error)
  }
}

async function openBook({ id }) {
  $('#library-error').textContent = ''
  try {
    saveLastPage()
    const { lastPage } = (await call('books')).find(item => item.id === id)
    book = { id, ...await call('open', { book: id }) }
    $('header').hidden = false
    $('#total').textContent = book.sizes.length
    pages.replaceChildren(...book.sizes.map((_, index) => createRow(index + 1)))
    goTo(lastPage)
    await showBooks()
  } catch (error) {
    $('#library-error').textContent = message(error)
  }
}

function confirmRemoval({ id, title }) {
  ask(`Видалити «${title}» разом із перекладами? Папка книги переміститься в Кошик.`, 'Видалити', async () => {
    $('#library-error').textContent = ''
    try {
      await call('remove', { book: id })
      if (book?.id === id) closeBook()
      await showBooks()
    } catch (error) {
      $('#library-error').textContent = message(error)
    }
  })
}

function closeBook() {
  clearTimeout(saveTimer)
  book = null
  $('header').hidden = true
  pages.replaceChildren(element('p', { className: 'hint' }, 'Оберіть книгу зліва або додайте PDF.'))
}

// Сторінки

const row = page => pages.children[page - 1]
const imageURL = page => `page/${book.id}/${page}.png`

function createRow(page) {
  const [width, height] = book.sizes[page - 1]
  const image = element('img', { loading: 'lazy', src: imageURL(page), alt: `Сторінка ${page}, оригінал` })
  image.style.aspectRatio = `${width} / ${height}`
  const node = element('section', { className: 'row' },
    element('div', { className: 'original' }, element('div', { className: 'number' }, page), image),
    element('div', { className: 'translation' }))
  node.dataset.page = page
  fillTranslation(node, page)
  return node
}

function fillTranslation(node, page) {
  const html = book.translations[page]
  const job = jobs.get(`${book.id}/${page}`)
  const parts = []
  if (html) {
    const article = element('article', { innerHTML: html })
    article.querySelectorAll('figure[data-box]').forEach(figure => addCrop(figure, page))
    parts.push(article)
  }
  const actions = element('div', { className: 'actions' })
  if (job?.pending) {
    // «Зупинити» стоїть збоку від місця «Перекласти», щоб запізнілий клік не запустив Claude
    actions.append(element('div', { className: 'status' }, 'Перекладаю…', element('button', { onclick: () => stop(page) }, 'Зупинити')))
  } else {
    if (job?.error) actions.append(element('p', { className: 'error', role: 'alert' }, job.error))
    actions.append(html
      ? element('button', { className: 'quiet', onclick: () => confirmRepeat(page) }, 'Перекласти ще раз')
      : element('button', { className: 'primary', onclick: () => translate(page) }, 'Перекласти'))
  }
  node.querySelector('.translation').replaceChildren(...parts, actions)
}

function addCrop(figure, page) {
  const [x, y, width, height] = figure.dataset.box.split(' ').map(Number)
  if (!(x >= 0 && y >= 0 && width > 0 && height > 0 && x + width <= 1.01 && y + height <= 1.01)) return
  const [pageWidth, pageHeight] = book.sizes[page - 1]
  const image = element('img', { loading: 'lazy', src: imageURL(page), alt: '' })
  const crop = element('div', { className: 'crop' }, image)
  crop.style.width = `${width * pageWidth * 1.5}px`
  crop.style.aspectRatio = `${width * pageWidth} / ${height * pageHeight}`
  image.style.width = `${100 / width}%`
  image.style.left = `${-100 * x / width}%`
  image.style.top = `${-100 * y / height}%`
  figure.prepend(crop)
}

// Переклад

async function translate(page) {
  const { id, translations } = book
  const key = `${id}/${page}`
  const update = () => book?.id === id && keepPosition(() => fillTranslation(row(page), page))
  jobs.set(key, { pending: true })
  update()
  try {
    const html = await call('translate', { book: id, page })
    jobs.delete(key)
    // Книгу могли закрити й відкрити знову: тоді translations вже інший об'єкт
    if (html) (book?.id === id ? book.translations : translations)[page] = html
  } catch (error) {
    jobs.set(key, { error: message(error) })
  }
  update()
  await showBooks()
}

const stop = page => call('stop', { book: book.id, page })

function confirmRepeat(page) {
  ask(`Перекласти сторінку ${page} ще раз? Це витратить ліміт Claude, а новий переклад замінить поточний.`, 'Перекласти ще раз', () => translate(page))
}

function ask(question, action, run) {
  const dialog = $('dialog')
  $('#question').textContent = question
  $('dialog .primary').textContent = action
  dialog.returnValue = ''
  dialog.onclose = () => dialog.returnValue === 'ok' && run()
  dialog.showModal()
}

// Положення читання

function currentPage() {
  const line = pages.scrollTop + pages.clientHeight / 3
  let page = 1
  while (page < book.sizes.length && row(page + 1).offsetTop <= line) page++
  return page
}

function rememberPosition() {
  const page = currentPage()
  if (page !== position.page) {
    clearTimeout(saveTimer)
    saveTimer = setTimeout(saveLastPage, 300)
  }
  position = { page, offset: pages.scrollTop - row(page).offsetTop, height: row(page).offsetHeight }
  if (document.activeElement !== $('#page')) $('#page').value = page
}

function saveLastPage() {
  clearTimeout(saveTimer)
  if (book) call('setLastPage', { book: book.id, page: position.page })
}

function goTo(page) {
  pages.scrollTop = row(page).offsetTop
  rememberPosition()
  $('#page').value = page
}

function keepPosition(change) {
  const current = row(currentPage())
  const top = current.offsetTop
  change()
  pages.scrollTop += current.offsetTop - top
  rememberPosition()
}

function restoreScaledPosition() {
  layoutWidth = pages.clientWidth
  if (!book) return
  const node = row(position.page)
  pages.scrollTop = node.offsetTop + position.offset * node.offsetHeight / position.height
  rememberPosition()
}

function setSize(size) {
  document.documentElement.style.setProperty('--size', `${size}rem`)
  localStorage.size = size
  restoreScaledPosition()
}

const size = () => Number(localStorage.size ?? 1.125)

$('#add').onclick = addBook
$('#previous').onclick = () => goTo(Math.max(1, currentPage() - 1))
$('#next').onclick = () => goTo(Math.min(book.sizes.length, currentPage() + 1))
$('#smaller').onclick = () => setSize(Math.max(0.875, size() - 0.125))
$('#larger').onclick = () => setSize(Math.min(2, size() + 0.125))
$('#page').onchange = event => {
  event.target.blur()
  const page = Number(event.target.value)
  goTo(Number.isInteger(page) && page >= 1 && page <= book.sizes.length ? page : currentPage())
}
// Прокрутка від зміни ширини приходить раніше за ResizeObserver і збила б запам'ятоване місце
pages.onscroll = () => book && pages.clientWidth === layoutWidth && rememberPosition()
new ResizeObserver(restoreScaledPosition).observe(pages)

closeBook()
setSize(size())
showBooks().catch(error => { $('#library-error').textContent = message(error) })
