//go:build js && wasm

package main

import (
	"encoding/json"
	"syscall/js"

	"yomigoro/shelfweb"
)

func main() {
	js.Global().Set("readShelf", js.FuncOf(func(_ js.Value, args []js.Value) any {
		n := args[0].Get("byteLength").Int()
		if n <= 0 || n > shelfweb.MaxArchive {
			return nil
		}
		data := make([]byte, n)
		js.CopyBytesToGo(data, args[0])
		books, err := shelfweb.Read(data)
		if err != nil {
			return nil
		}
		output, err := json.Marshal(books)
		if err != nil {
			return nil
		}
		return string(output)
	}))
	select {}
}
