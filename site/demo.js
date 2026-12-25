const translation = document.querySelector('#translation')
const button = Object.assign(document.createElement('button'), { textContent: 'Перекласти' })

translation.hidden = true
document.querySelector('#page').append(button)

button.onclick = () => {
  button.disabled = true
  button.textContent = 'Перекладаю…'
  setTimeout(() => {
    button.remove()
    translation.hidden = false
    translation.tabIndex = -1
    translation.focus({ preventScroll: true })
  }, 900)
}
