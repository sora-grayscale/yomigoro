import {readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
import {indexBook, search} from './site/search.js'

const data = JSON.parse(readFileSync(new URL('../core/testdata/shelf_search.json', import.meta.url)))
const books = data.books.map(book => ({...book, key:indexBook(book)}))
for (const [query, expected] of data.cases) {
  assert.deepEqual(search(books,query).map(b => b.title), expected, query)
}
assert.equal(search(books,'  '), books)
