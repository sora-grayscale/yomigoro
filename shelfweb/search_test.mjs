import {isbn13} from './site/isbn.js'
import {candidates} from './site/catalog.js'
import {readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
import {indexBook, search} from './site/search.js'

const data = JSON.parse(readFileSync(new URL('../core/testdata/shelf_search.json', import.meta.url)))
const books = data.books.map(book => ({...book, key:indexBook(book)}))
for (const [query, expected] of data.cases) {
  assert.deepEqual(search(books,query).map(b => b.title), expected, query)
}
assert.equal(search(books,'  '), books)

function record(title, isbn, extra = {}) {
  return {'bibnl-rdf:RDF':{'dcndl:BibResource':{
    'dcndl:materialType_rdfs:label-s':'図書',
    'dc:title':{'rdf:Description':{'rdf:value-s':title}},
    'dc:creator-s':['著者','翻訳者'],
    'rdfs:seeAlso_rdf:resource-u':'http://iss.ndl.go.jp/isbn/' + isbn,
    'dcterms:extent-s':'210p ; 18cm',
    ...extra
  }}}
}
const list = [
  null, record('銀河鉄道の夜を読む','9784591088562'),
  record('銀河鉄道の夜','9784062157407'),
  record('銀河鉄道の夜','4062157403'),
  record('銀河鉄道の夜','9784062157400'),
  record('銀河鉄道の夜','9784337267022',{'dcndl:materialType_rdfs:label-s':'録音資料'}),
  record('ほかの本','9784337267022')
]
const found = candidates({list},'銀河鉄道の夜')
assert.deepEqual(found.map(book => book.isbn),['9784062157407','9784591088562'])
assert.equal(found[0].pages,210)
assert.equal(found[0].author,'著者、翻訳者')
assert.throws(() => candidates({},'本'))

for (const [raw, expected] of JSON.parse(readFileSync(new URL('../core/testdata/isbn.json', import.meta.url)))) {
  assert.equal(isbn13(raw),expected,raw)
}
