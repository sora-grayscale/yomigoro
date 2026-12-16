import {isbn13} from './isbn.js'
import {indexBook, search} from './search.js'

const text = value => typeof value === 'string' ? value.trim() : ''
const strings = value => [value].flat().map(text).filter(Boolean)
const literal = value => text(value?.['rdf:Description']?.['rdf:value-s'])

export function candidates(data, query) {
  if (!Array.isArray(data?.list)) throw new Error('Invalid response')
  const byISBN = new Map()
  for (const item of data.list) {
    const row = item?.['bibnl-rdf:RDF']?.['dcndl:BibResource']
    if (row?.['dcndl:materialType_rdfs:label-s'] !== '図書') continue
    const ids = new Set(strings(row['rdfs:seeAlso_rdf:resource-u'])
      .map(url => isbn13(url.match(/^https?:\/\/iss\.ndl\.go\.jp\/isbn\/([\dXx-]+)$/)?.[1]))
      .filter(Boolean))
    if (ids.size !== 1) continue
    const [isbn] = ids
    const title = literal(row['dc:title'])
    const author = strings(row['dc:creator-s']).join('、')
    if (!title || !author || byISBN.has(isbn)) continue
    const volume = literal(row['dcndl:volume'])
    const edition = strings(row['dcndl:edition-s']).join(' ')
    const fullTitle = [title, volume, edition].filter(Boolean).join(' ')
    if (fullTitle.length > 500 || author.length > 300) continue
    const book = {
      title: fullTitle, author, isbn,
      pages: Number(text(row['dcterms:extent-s']).match(/^(\d{1,5})\s*p\b/)?.[1]) || '',
      publisher: text(row['dcterms:publisher']?.['foaf:Agent']?.['foaf:name-s']),
      date: text(row['dcterms:date-s']),
      title_reading: text(item?.common?.titleYomi)
    }
    byISBN.set(isbn, {...book, key:indexBook(book)})
  }
  const exact = indexBook({title:query}).title
  return search([...byISBN.values()],query).sort((a,b) =>
    Number(b.key.title === exact) - Number(a.key.title === exact))
}

export async function lookup(query, signal) {
  const url = new URL('https://jpsearch.go.jp/api/item/search/bibnl-default')
  url.searchParams.set('size','20')
  url.searchParams.set('keyword',query)
  const response = await fetch(url, {
    signal, credentials:'omit', referrerPolicy:'no-referrer', redirect:'error', cache:'no-store'
  })
  if (!response.ok) throw new Error('Catalog unavailable')
  return candidates(await response.json(),query)
}
