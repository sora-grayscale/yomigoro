// Keep the indexed fields separate so a word cannot span title and author.
const oldForms = '齋齊斉國櫻學會體澤邊邉髙﨑濱廣圓鐵實氣與寶黑廳靜讀變樂賣聲壽藝澁眞將當'
const newForms = '斎斎斎国桜学会体沢辺辺高崎浜広円鉄実気与宝黒庁静読変楽売声寿芸渋真将当'
const variants = new Map([...oldForms].map((c,i) => [c,newForms[i]]))

function fold(text) {
  return (text || '').normalize('NFKC').toLowerCase()
    .replace(/[ァ-ヶ]/g, c => String.fromCharCode(c.charCodeAt(0)-0x60))
    .replace(/[\p{Script=Han}々]/gu, c => variants.get(c) || c)
    .replace(/([\p{Script=Han}々])っ(?=ち[ゃゅょ])/gu, '$1')
    .replace(/[\s\p{P}\p{S}]/gu, '')
}

// Match readings even when catalog records spell particles phonetically.
function spoken(text) {
  return text.replaceAll('ー','').replaceAll('わ','は').replaceAll('を','お')
    .replaceAll('え','へ').replaceAll('ぢ','じ').replaceAll('づ','ず')
}

function checkDigit(prefix) {
  let sum = 0
  for (let i = 0; i < 12; i++) sum += Number(prefix[i]) * (i % 2 ? 3 : 1)
  return (10 - sum % 10) % 10
}

// Keep the catalog value intact. Compare equivalent valid 10/13 digit editions.
export function isbn13(value) {
  if (!value) return ''
  const digits = value.normalize('NFKC').replace(/[\s‐-―−ー-]/gu,'').toUpperCase()
  if (/^97[89]\d{10}$/.test(digits)) {
    return checkDigit(digits) === Number(digits[12]) ? digits : ''
  }
  if (!/^\d{9}[\dX]$/.test(digits)) return ''
  let sum = 0
  for (let i = 0; i < 10; i++) {
    sum += (digits[i] === 'X' ? 10 : Number(digits[i])) * (10-i)
  }
  if (sum % 11) return ''
  const prefix = '978' + digits.slice(0,9)
  return prefix + checkDigit(prefix)
}

export function indexBook(book) {
  return {
    title: fold(book.title), subtitle: fold(book.subtitle), author: fold(book.author),
    titleReading: spoken(fold(book.title_reading)),
    authorReading: spoken(fold(book.author_reading)),
    isbn: isbn13(book.isbn)
  }
}

function fieldScore(field, term, prefix, contains) {
  if (!term) return 0
  if (field.startsWith(term)) return prefix
  return field.includes(term) ? contains : 0
}

function score(key,{word,reading}) {
  if (key.title.startsWith(word)) return 100
  if (key.title.includes(word) || key.subtitle.includes(word)) return 80
  return Math.max(fieldScore(key.titleReading,reading,75,65),
    fieldScore(key.author,word,70,60), fieldScore(key.authorReading,reading,70,60))
}

export function search(books,query) {
  if (!query.trim()) return books
  const isbn = isbn13(query)
  if (isbn) return books.filter(book => book.key.isbn === isbn)
  const words = query.split(/\s+/).map(fold).filter(Boolean)
    .map(word => ({word,reading: spoken(word)}))
  if (!words.length) return []
  const found = []
  for (const book of books) {
    let total = 0
    for (const word of words) {
      const points = score(book.key,word)
      if (!points) { total = 0; break }
      total += points
    }
    if (total) found.push({book,total})
  }
  found.sort((a,b) => b.total - a.total ||
    (a.book.key.title < b.book.key.title ? -1 : a.book.key.title > b.book.key.title ? 1 : 0))
  return found.map(result => result.book)
}
