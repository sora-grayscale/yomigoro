const prefix = 'yomigoro-' + self.registration.scope + '-'
const name = prefix + '__VERSION__'
const files = ['./','./style.css','./app.js','./manifest.webmanifest',
  './catalog.js','./isbn.js','./search.js','./license.txt','./go-license.txt','./icon.png','./reader.js','./wasm_exec.js','./reader.wasm']
self.oninstall = event => event.waitUntil(caches.open(name).then(cache => cache.addAll(files)))
self.onactivate = event => event.waitUntil((async () => {
  for (const key of await caches.keys()) {
    if (key.startsWith(prefix) && key !== name) await caches.delete(key)
  }
  await clients.claim()
})())
self.onfetch = event => {
  if (event.request.method === 'GET' && event.request.url.startsWith(self.registration.scope)) {
    event.respondWith(caches.open(name).then(cache => cache.match(event.request))
      .then(hit => hit || fetch(event.request)))
  }
}
