'use strict'
const $ = selector => document.querySelector(selector)
const labels = ['読了','読書中','積読','中断','ほしい']
let books = [], archive, filter = 'すべて', limit = 50
const normalize = text => text.normalize('NFKC').toLowerCase()

for (const label of ['すべて','読書中','積読','ほしい','読了','中断']) {
  const button = document.createElement('button')
  button.textContent = label
  button.onclick = () => { filter = label; render() }
  $('nav').append(button)
}

function render(more = false) {
  const query = normalize($('#query').value.trim())
  const matches = books.filter(b => (filter === 'すべて' || filter === b.label) && b.key.includes(query))
  $('#count').textContent = matches.length + ' 冊'
  for (const button of $('nav').children) {
    button.setAttribute('aria-pressed', button.textContent === filter)
  }
  if (!more) {
    $('ul').textContent = matches.length ? '' : '該当する本はありません'
    limit = 50
  } else limit += 50
  for (const b of matches.slice(limit - 50, limit)) {
    const item = document.createElement('li')
    const body = document.createElement('div')
    const title = document.createElement('strong')
    title.textContent = [b.title,b.subtitle].filter(Boolean).join(' ')
    const by = document.createElement('span')
    by.textContent = b.author
    body.append(title, by)
    if (b.status === 1 && b.pages > 0) {
      const bar = document.createElement('progress')
      bar.max = b.pages
      bar.value = b.current_page || 0
      bar.setAttribute('aria-label','読書進捗')
      by.textContent += ' · ' + bar.value + ' / ' + bar.max + ' 頁'
      body.append(bar)
    }
    const label = document.createElement('small')
    label.textContent = b.label
    item.append(body, label)
    $('ul').append(item)
  }
  $('#more').hidden = matches.length <= limit
}
$('#query').oninput = () => render()
$('#more').onclick = () => render(true)

function read(file) {
  return new Promise((resolve,reject) => {
    const worker = new Worker('./reader.js')
    const finish = data => {
      clearTimeout(timer)
      worker.terminate()
      if (Array.isArray(data)) resolve(data)
      else reject()
    }
    const timer = setTimeout(() => finish(null), 30000)
    worker.onmessage = event => finish(event.data)
    worker.onerror = () => finish(null)
    worker.postMessage(file)
  })
}

async function display(file, saved) {
  if (file.size > 32 * 1024 * 1024) return '32 MiB を超えるファイルは開けません。'
  let rows
  try { rows = await read(file) }
  catch { return '本棚を開けません。通信状態とバックアップの形式・内容をご確認ください。' }
  books = rows.map(b => ({...b, label: labels[b.wanted ? 4 : b.status],
    key: normalize([b.title,b.subtitle,b.author].join(' '))}))
  archive = file
  URL.revokeObjectURL($('#download').href)
  $('#download').href = URL.createObjectURL(file)
  $('#download').download = file.name || 'Yomigoro.backup'
  $('#intro').hidden = true
  $('#shelf').hidden = $('#actions').hidden = false
  $('#save').hidden = saved
  $('#source').textContent = (saved ? '保存済み' : '未保存') + ' · ' + (file.name || '本棚')
  $('details').open = false
  filter = 'すべて'
  $('#query').value = ''
  render()
  return saved ? '' : '閲覧中です。端末に残すには「未保存」を開いて保存してください。'
}

// Resolve only once the entire transaction commits, including quota checks.
function storage(action) {
  return new Promise((resolve,reject) => {
    const request = indexedDB.open('yomigoro-shelf', 1)
    request.onupgradeneeded = () => request.result.createObjectStore('files')
    request.onerror = request.onblocked = () => reject()
    request.onsuccess = () => {
      const db = request.result
      const tx = db.transaction('files', ['save','clear'].includes(action) ? 'readwrite' : 'readonly')
      const store = tx.objectStore('files')
      let result
      tx.oncomplete = () => resolve(result)
      tx.onabort = () => reject()
      db.close()
      if (action === 'clear') store.clear()
      else if (action === 'save') {
        const current = store.get('current')
        current.onsuccess = () => {
          result = !!current.result
          if (result) store.put(current.result, 'previous')
          store.put(archive, 'current')
        }
      } else {
        const get = store.get(action)
        get.onsuccess = () => { result = get.result }
      }
    }
  })
}

async function run(operation) {
  const controls = document.querySelectorAll('details button')
  controls.forEach(b => b.disabled = true)
  $('#message').textContent = '処理中…'
  try { $('#message').textContent = await operation() }
  catch { $('#message').textContent = '端末の保存領域を利用できません。元のファイルを保管してください。' }
  finally { controls.forEach(b => b.disabled = false) }
}
$('#pick').onclick = () => $('#file').click()
$('#file').onchange = event => {
  const file = event.target.files[0]
  event.target.value = ''
  if (file) run(() => display(file, false))
}
$('#save').onclick = () => run(async () => {
  if (!$('#forget').hidden && !confirm('保存中の本棚を前回分に移します。それより古い保存分は削除されます。続けますか？')) return ''
  const permission = navigator.storage?.persist?.().catch(() => undefined)
  $('#previous').hidden = !(await storage('save'))
  showDurability(await permission)
  $('#save').hidden = true
  $('#forget').hidden = false
  $('#source').textContent = '保存済み · ' + (archive.name || '本棚')
  return 'この端末に保存しました。元のファイルも別に保管してください。'
})
$('#previous').onclick = () => run(async () => {
  const file = await storage('previous')
  return file ? display(file, false) : '前回分はありません。'
})
$('#forget').onclick = () => run(async () => {
  if (!confirm('前回分を含め、このサイトに保存した本棚を削除しますか？')) return ''
  await storage('clear')
  location.reload()
  return ''
})
function showDurability(granted) {
  const status = $('#durability')
  status.hidden = false
  status.textContent = granted ? 'ブラウザの永続ストレージが有効です。'
    : '永続保存を確認できません。空き容量が不足すると本棚が消える場合があります。'
}

async function prepareOffline() {
  const status = $('#offline')
  try {
    await navigator.serviceWorker.register('./sw.js')
    const registration = await navigator.serviceWorker.ready
    if (!registration.active) throw new Error()
    status.textContent = 'オフライン閲覧の準備ができました。'
  } catch {
    status.textContent = 'オフライン閲覧を準備できません。通信環境とブラウザの設定をご確認ください。'
  }
}
prepareOffline()
run(async () => {
  const file = await storage('current')
  if (!file) return ''
  $('#forget').hidden = false
  $('#previous').hidden = !(await storage('previous'))
  showDurability(await navigator.storage?.persisted?.().catch(() => undefined))
  return display(file, true)
})
