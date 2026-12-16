import {lookup} from './catalog.js'
import {indexBook, search} from './search.js'
const $ = selector => document.querySelector(selector)
const labels = ['読了','読書中','積読','中断','ほしい']
let revision, confirmed, editing, correcting, busy = false
let books = [], archive, filter = 'すべて', limit = 50

for (const label of ['すべて','読書中','積読','ほしい','読了','中断']) {
  const button = document.createElement('button')
  button.textContent = label
  button.onclick = () => { filter = label; render() }
  $('nav').append(button)
}

function render(more = false) {
  const visible = filter === 'すべて' ? books : books.filter(b => filter === b.label)
  const matches = search(visible, $('#query').value)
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
    if (b.status === 1 && !b.pages && b.current_page) {
      by.textContent = [b.author, b.current_page + ' ページ'].filter(Boolean).join(' · ')
    }
    if (b.status === 1 && b.pages > 0) {
      const bar = document.createElement('progress')
      bar.max = b.pages
      bar.value = b.current_page || 0
      bar.setAttribute('aria-label','読書進捗')
      by.textContent += ' · ' + bar.value + ' / ' + bar.max + ' 頁'
      body.append(bar)
    }
    if ($('#save').hidden && (b.status === 1 || (b.status === 2 && !b.wanted))) {
      const record = document.createElement('button')
      record.textContent = 'ページを記録・読了'
      record.onclick = () => openEditor(b)
      body.append(record)
    }
    if ($('#save').hidden) {
      const edit = document.createElement('button')
      edit.textContent = '編集'
      edit.setAttribute('aria-label', title.textContent + 'を編集')
      edit.onclick = () => openEditor(b, true)
      body.append(edit)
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

function read(file, change) {
  return new Promise((resolve,reject) => {
    const worker = new Worker('./reader.js')
    const finish = data => {
      clearTimeout(timer)
      worker.terminate()
      if (Array.isArray(data?.rows)) resolve(data)
      else reject()
    }
    const timer = setTimeout(() => finish(null), 30000)
    worker.onmessage = event => finish(event.data)
    worker.onerror = () => finish(null)
    worker.postMessage({file, change})
  })
}

async function display(file, saved) {
  if (file.size > 32 * 1024 * 1024) return '32 MiB を超えるファイルは開けません。'
  let rows
  try { rows = (await read(file)).rows }
  catch { return '開けませんでした。よみごろで保存した .backup ファイルを選んでください。初回はインターネット接続が必要です。' }
  showShelf(file, saved, rows)
  return saved ? '' : 'まだ保存していません。冊数を確認してから保存してください。'
}

function showShelf(file, saved, rows, keepFilter = false) {
  books = rows.map(b => ({...b, label: labels[b.wanted ? 4 : b.status],
    key: indexBook(b)}))
  archive = file
  URL.revokeObjectURL($('#download').href)
  $('#download').href = URL.createObjectURL(file)
  $('#download').download = file.name || 'Yomigoro.backup'
  $('#intro').hidden = true
  $('#shelf').hidden = $('#actions').hidden = false
  $('#back').hidden = saved
  $('#save').hidden = saved
  $('#add').hidden = !saved
  showCopyStatus()
  $('#files').hidden = false
  $('#source').textContent = (saved ? '保存済み' : '未保存') + ' · ' + (file.name || '本棚')
  $('details').open = false
  if (!keepFilter) { filter = 'すべて'; $('#query').value = '' }
  render()

}

// Resolve only once the entire transaction commits, including quota checks.
function storage(action, file) {
  return new Promise((resolve,reject) => {
    const request = indexedDB.open('yomigoro-shelf', 1)
    request.onupgradeneeded = () => request.result.createObjectStore('files')
    request.onerror = () => reject()
    request.onsuccess = () => {
      const db = request.result
      const writing = action === 'save' || action === 'clear' || action === 'confirmCopy'
      const tx = db.transaction('files', writing ? 'readwrite' : 'readonly')
      const store = tx.objectStore('files')
      let result, next, conflict = false
      tx.oncomplete = () => {
        if (writing || action === 'current') revision = next
        resolve(result)
      }
      tx.onabort = () => reject(conflict ? 'conflict' : 'storage')
      db.close()
      const token = store.get('revision')
      token.onsuccess = () => {
        next = token.result
        if (writing) {
          if (next !== revision) {
            conflict = true
            tx.abort()
            return
          }
          if (action === 'confirmCopy') {
            result = {revision:next, at:Date.now()}
            store.put(result,'confirmed')
            return
          }
          next = crypto.randomUUID()
          if (action === 'clear') store.clear()
          store.put(next, 'revision')
        }
        if (action === 'clear') return
        const get = store.get(writing ? 'current' : action)
        get.onsuccess = () => {
          result = get.result
          if (writing) {
            if (result) store.put(result, 'previous')
            store.put(file, 'current')
          }
        }
      }
    }
  })
}

const storageError = reason => reason === 'conflict'
  ? '別の画面で本棚が変わりました。再読み込みしてからやり直してください。'
  : '端末に保存できません。空き容量とブラウザの設定をご確認ください。'

async function run(operation) {
  if (busy) return
  busy = true
  const controls = document.querySelectorAll('details button,#confirmCopy,#save,#back,#start,#import,#add')
  controls.forEach(b => b.disabled = true)
  $('#message').textContent = '処理中…'
  try { $('#message').textContent = await operation() }
  catch (reason) { $('#message').textContent = storageError(reason) }
  finally { busy = false; controls.forEach(b => b.disabled = false) }
}
$('#import').onclick = $('#pick').onclick = () => $('#file').click()
$('#file').onchange = event => {
  const file = event.target.files[0]
  event.target.value = ''
  if (file) run(() => display(file, false))
}
$('#save').onclick = () => run(async () => {
  if (!$('#forget').hidden && !confirm('保存中の本棚を前回分に移します。それより古い保存分は削除されます。続けますか？')) return ''
  const permission = navigator.storage?.persist?.().catch(() => undefined)
  $('#previous').hidden = !(await storage('save', archive))
  showDurability(await permission)
  $('#back').hidden = $('#save').hidden = true
  $('#add').hidden = false
  showCopyStatus()
  render()
  $('#forget').hidden = false
  $('#source').textContent = '保存済み · ' + (archive.name || '本棚')
  return '保存しました。「本棚のコピーを保存」で別の場所にも残せます。'
})
$('#back').onclick = () => location.reload()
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
  status.textContent = granted ? '空き容量が減っても本棚を残す設定が有効です。'
    : '空き容量が不足すると本棚が消える場合があります。'
}

async function prepareOffline() {
  const status = $('#offline')
  try {
    await navigator.serviceWorker.register('./sw.js')
    const registration = await Promise.race([
      navigator.serviceWorker.ready,
      new Promise((_,reject) => setTimeout(reject, 30000))
    ])
    if (!registration.active) throw new Error()
    status.textContent = '電波がなくても本棚を開けます。'
  } catch {
    status.textContent = '電波がないと使えない場合があります。通信環境とブラウザの設定をご確認ください。'
  }
}
prepareOffline()
run(async () => {
  const file = await storage('current')
  if (!file) return ''
  $('#files').hidden = $('#forget').hidden = false
  $('#previous').hidden = !(await storage('previous'))
  showDurability(await navigator.storage?.persisted?.().catch(() => undefined))
  confirmed = await storage('confirmed')
  return display(file, true)
})

$('#help').onclick = $('#install').onclick = () => {
  $('#guide').showModal()
  $('#guide').scrollTop = 0
}
$('#closeGuide').onclick = () => $('#guide').close()
function showCopyStatus() {
  const status = $('#backupStatus')
  $('#confirmCopy').hidden = true
  status.hidden = !$('#save').hidden
  status.textContent = confirmed && confirmed.revision === revision
    ? 'この本棚のコピーを確認した日　' + new Date(confirmed.at).toLocaleDateString('ja-JP')
    : confirmed ? '前回のコピー確認後に変更があります。新しいコピーを残しましょう。'
      : '端末の故障に備えて、コピーを端末の外にも残しましょう。'
}
$('#confirmCopy').onclick = () => run(async () => {
  confirmed = await storage('confirmCopy')
  showCopyStatus()
  return 'コピーの確認日を記録しました。'
})
$('#download').onclick = () => {
  $('#confirmCopy').hidden = !$('#save').hidden || busy || $('form').inert
  $('#message').textContent = '「ファイル」アプリなどで保存を確認してください。機種変更の前に、端末の外にもコピーを残しましょう。'
}
$('#start').onclick = $('#add').onclick = () => openEditor(null)
$('#cancel').onclick = () => $('#editor').close()

let selected, request
function clearSelection() {
  selected = null
  $('#edition').hidden = true
  $('#lookup').disabled = !$('#title').value.trim()
}
$('#title').oninput = clearSelection
$('#closeCatalog').onclick = () => $('#catalog').close()
$('#catalog').onclose = () => {
  request?.abort()
  request = null
}
$('#lookup').onclick = async () => {
  const query = $('#title').value.trim()
  if (!query || editing || busy) return
  const dialog = $('#catalog')
  const status = $('#catalogStatus')
  const list = $('#matches')
  list.replaceChildren()
  status.textContent = '「' + query + '」を検索中…'
  dialog.showModal()
  dialog.scrollTop = 0
  const controller = request = new AbortController()
  const timer = setTimeout(() => controller.abort(), 9000)
  try {
    const results = await lookup(query,controller.signal)
    if (!dialog.open || request !== controller) return
    const owned = new Set(books.map(book => book.key.isbn))
    status.textContent = results.length
      ? '巻数や版を確認してください。選ぶとタイトル・著者・総ページ数を置き換えます。'
      : '候補が見つかりませんでした。短い書名で試すか、戻って手入力してください。'
    for (const book of results) {
      const button = document.createElement('button')
      button.disabled = owned.has(book.isbn)
      button.textContent = book.title + (button.disabled ? '（登録済み）' : '')
      const info = document.createElement('span')
      info.textContent = [book.author, book.publisher, book.date, book.pages && book.pages + '頁',
        'ISBN ' + book.isbn].filter(Boolean).join(' · ')
      button.append(info)
      button.onclick = () => {
        selected = book
        $('#title').value = book.title
        $('#author').value = book.author
        $('#pages').value = book.pages
        $('#edition').textContent = 'ISBN ' + book.isbn + '（タイトルを変えると解除）'
        $('#edition').hidden = false
        $('#error').textContent = ''
        dialog.close()
        $('#mode').focus()
      }
      list.append(button)
    }
  } catch {
    if (request === controller) status.textContent = '検索できませんでした。通信環境を確認するか、戻って手入力してください。'
  } finally { clearTimeout(timer) }
}

function openEditor(book, details = false) {
  if (busy) return
  editing = book
  correcting = details
  $('form').reset()
  clearSelection()
  $('#editTitle').textContent = details ? '本の情報を編集' : book ? book.title : '本を追加'
  $('#error').textContent = ''
  $('#newBook').hidden = !!book && !details
  $('#title').required = !book || details
  $('#lookup').hidden = $('#privacy').hidden = $('#modeInput').hidden = details
  if (details) {
    $('#title').value = book.title
    $('#author').value = book.author
    $('#pages').value = book.pages || ''
    $('#edition').hidden = !book.isbn
    $('#edition').textContent = 'ISBN ' + book.isbn
  }
  $('#page').value = book?.current_page || 0
  $('#page').max = book?.pages > 0 ? book.pages : 99999
  updateMode()
  $('#editor').showModal()
  if (book && !details) $('#page').select()
}

$('#mode').onchange = updateMode
function updateMode() {
  const mode = $('#mode').value
  $('#progressInput').hidden = $('#page').disabled = correcting || !!mode
  $('#error').textContent = ''
  if (correcting) {
    $('button[type=submit]').textContent = '変更を保存'
    $('#hint').textContent = (editing.current_page ? editing.current_page + ' ページまで記録済みです。' : '') +
      '読書記録やメモ、ISBNはそのまま残ります。'
    return
  }
  $('button[type=submit]').textContent = mode ? '読了として保存' : 'この端末に保存'
  $('#hint').textContent = mode === 'today'
    ? '今日を読了日にします。残りのページは今日の読書量に加えません。'
    : mode === 'undated' ? '読了日を空欄にします。今日の読書量には加えません。'
    : editing ? '前回は ' + (editing.current_page || 0) + ' ページです。' + (editing.pages > 0 ? '全 ' + editing.pages + ' ページ。' : '')
    : 'まだ読み始めていない本は、0 のまま保存すると「積読」に入ります。'
}

$('form').onsubmit = async event => {
  event.preventDefault()
  const form = event.target
  if (form.inert) return
  const finish = $('#mode').value
  const page = finish ? 0 : Number($('#page').value)
  const pages = Number($('#pages').value)
  if (correcting && pages && pages < (editing.current_page || 0)) {
    $('#error').textContent = '総ページ数は記録済みの ' + editing.current_page + ' ページ以上にするか、空欄にしてください。'
    return
  }
  if (!editing && pages && page > pages) {
    $('#error').textContent = '総ページ数を超えています。ページ数を確認してください。'
    return
  }
  if (!correcting && !finish && editing && page === (editing.current_page || 0)) {
    $('#editor').close()
    return
  }
  const now = new Date()
  const day = new Date(now.getTime() - now.getTimezoneOffset()*60000).toISOString().slice(0,10)
  const fields = {title:$('#title').value.trim(), author:$('#author').value.trim(), pages}
  if (correcting && fields.title === editing.title.trim() &&
      fields.author === editing.author.trim() && pages === (editing.pages || 0)) {
    $('#editor').close()
    return
  }
  const change = correcting ? {id:editing.id, day, details:fields}
    : {id:editing?.id, ...fields, page, day, finish}
  if (!editing && selected?.title === change.title) change.isbn = selected.isbn
  if (!archive && !$('#forget').hidden) {
    $('#error').textContent = '保存した本棚を開けません。先に「本棚の管理」で保存分をご確認ください。'
    return
  }
  form.inert = true
  $('#editor').oncancel = e => e.preventDefault()
  $('#error').textContent = '保存中…'
  try {
    const permission = !archive && navigator.storage?.persist?.().catch(() => undefined)
    const {rows,bytes} = await read(archive,change)
    const file = new File([bytes], 'よみごろ-' + day + '.backup', {type:'application/zip'})
    $('#previous').hidden = !(await storage('save',file))
    $('#forget').hidden = false
    if (!archive) showDurability(await permission)
    const keep = editing && (correcting || finish || filter !== '積読')
    showShelf(file,true,rows,keep)
    $('#message').textContent = correcting ? '「' + fields.title + '」の情報を更新しました。'
      : finish
      ? '「' + (editing?.title || change.title) + '」を読了にしました。' + (finish === 'today' ? '読了日は ' + day + ' です。' : '読了日は空欄です。')
      : editing ? page + ' ページまで記録しました。' : change.title + ' を本棚に追加しました。'
    $('#editor').close()
  } catch (reason) {
    $('#error').textContent = reason ? storageError(reason) : '変更できませんでした。元の本棚を残しました。ファイルの内容とサイズをご確認ください。'
  } finally {
    form.inert = false
    $('#editor').oncancel = null
  }
}
