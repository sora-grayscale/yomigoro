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

export function indexBook(book) {
  return [fold(book.title),fold(book.subtitle),fold(book.author)]
}

// Prefix and substring weights follow the title/author subset of searchShelf.
function score([title,subtitle,author],word) {
  if (title.startsWith(word)) return 100
  if (title.includes(word) || subtitle.includes(word)) return 80
  if (author.startsWith(word)) return 70
  return author.includes(word) ? 60 : 0
}

export function search(books,query) {
  if (!query.trim()) return books
  const words = query.split(/\s+/).map(fold).filter(Boolean)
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
    (a.book.key[0] < b.book.key[0] ? -1 : a.book.key[0] > b.book.key[0] ? 1 : 0))
  return found.map(result => result.book)
}
