// Each import gets a fresh worker. No archive data leaves this thread
// other than the fields needed to show the shelf.
importScripts('./wasm_exec.js')
onmessage = async ({data}) => {
  try {
    const go = new Go()
    const bytes = await (await fetch('./reader.wasm')).arrayBuffer()
    const {instance} = await WebAssembly.instantiate(bytes, go.importObject)
    go.run(instance)
    const result = readShelf(new Uint8Array(await data.arrayBuffer()))
    postMessage(result ? JSON.parse(result) : null)
  } catch {
    postMessage(null)
  }
}
