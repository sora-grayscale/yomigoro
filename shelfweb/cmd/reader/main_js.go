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
		if n < 0 || n > shelfweb.MaxArchive {
			return nil
		}
		data := make([]byte, n)
		js.CopyBytesToGo(data, args[0])
		if len(args) > 1 {
			var change shelfweb.Change
			if json.Unmarshal([]byte(args[1].String()), &change) != nil {
				return nil
			}
			updated, err := shelfweb.Edit(data, change)
			if err != nil {
				return nil
			}
			array := js.Global().Get("Uint8Array").New(len(updated))
			js.CopyBytesToJS(array, updated)
			return array
		}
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
