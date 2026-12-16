package shelfweb

import (
	"archive/zip"
	"bytes"
	"testing"
)

func part(t *testing.T, data []byte, name string) []byte {
	t.Helper()
	z, err := zip.NewReader(bytes.NewReader(data), int64(len(data)))
	if err != nil {
		t.Fatal(err)
	}
	for _, f := range z.File {
		if f.Name == name {
			b, err := content(f, maxIndex)
			if err != nil {
				t.Fatal(err)
			}
			return b
		}
	}
	t.Fatal("missing", name)
	return nil
}

func TestEdit(t *testing.T) {
	const day = "2026-12-16"
	apply := func(in []byte, c Change) []byte {
		t.Helper()
		out, err := Edit(in, c)
		if err != nil {
			t.Fatal(err)
		}
		return out
	}
	data := apply(nil, Change{Title: "本@@@@@の話", Pages: 120, Day: day})
	id := 1
	for _, page := range []int{10, 30, 21} {
		data = apply(data, Change{ID: &id, Page: page, Day: day})
	}
	data = apply(data, Change{ID: &id, Page: 45, Day: "2026-12-17"})
	books, err := Read(data)
	if err != nil || len(books) != 1 || books[0].Title != "本@@@@@の話" || books[0].Page != 45 || books[0].Status != 1 {
		t.Fatal(books, err)
	}
	if log := string(part(t, data, "reading_log.backup")); log != `[{"book_id":1,"day":"2026-12-16","from_page":0,"to_page":21},{"book_id":1,"day":"2026-12-17","from_page":21,"to_page":45}]` {
		t.Fatal(log)
	}
	for _, bad := range []Change{{ID: &id, Page: 121, Day: day}, {Title: "  ", Day: day}, {Title: "a", Day: "2026-02-29"}, {ID: &id, Page: -1, Day: day}} {
		if _, err := Edit(data, bad); err == nil {
			t.Fatal("accepted invalid change")
		}
	}
}

func TestPreserveBackup(t *testing.T) {
	var buf bytes.Buffer
	z := zip.NewWriter(&buf)
	parts := map[string]string{"info.txt": "App version: test\nBackup version: 5", "1.jpg": "cover", "book_memos.backup": `[{"book_id":1,"text":"memo","created":"2026-12-16"}]`, "challenges.backup": "targets", "books.backup": `{"id":1,"title":"本","author":"","status":1,"extra":9007199254740993}@@@@@{"id":7,"deleted":1,"title":"削除","author":"","status":1}`}
	for name, v := range parts {
		w, err := z.Create(name)
		if err != nil {
			t.Fatal(err)
		}
		if _, err = w.Write([]byte(v)); err != nil {
			t.Fatal(err)
		}
	}
	if err := z.Close(); err != nil {
		t.Fatal(err)
	}
	id := 1
	data, err := Edit(buf.Bytes(), Change{ID: &id, Page: 10, Day: "2026-12-16"})
	if err != nil {
		t.Fatal(err)
	}
	data, err = Edit(data, Change{Title: "新刊", Day: "2026-12-16"})
	if err != nil {
		t.Fatal(err)
	}
	for name, v := range parts {
		if name != "books.backup" && string(part(t, data, name)) != v {
			t.Fatal(name)
		}
	}
	if !bytes.Contains(part(t, data, "books.backup"), []byte("9007199254740993")) {
		t.Fatal("lost extension field")
	}
	books, err := Read(data)
	if err != nil || len(books) != 2 || books[1].ID != 8 {
		t.Fatal(books, err)
	}
}
