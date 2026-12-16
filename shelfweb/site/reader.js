// Parse the finished archive before offering it for storage.
importScripts('./wasm_exec.js')
onmessage = async ({data: {file, change}}) => {
  try {
    const go = new Go()
    const bytes = await (await fetch('./reader.wasm')).arrayBuffer()
    const {instance} = await WebAssembly.instantiate(bytes, go.importObject)
    go.run(instance)
    const input = file ? new Uint8Array(await file.arrayBuffer()) : new Uint8Array()
    const output = change ? readShelf(input, JSON.stringify(change)) : input
    const result = output && readShelf(output)
    if (!result) throw new Error()
    postMessage({rows:JSON.parse(result), bytes:change ? output : null}, change ? [output.buffer] : [])
  } catch {
    postMessage(null)
  }
}
