package backup

import (
	"bytes"
	"encoding/json"
	"testing"
)

func TestDetailsPreserveReading(t *testing.T) {
	const day = "2026-12-16"
	id := 1
	input := fixture(t, "5", `{"id":1,"status":1,"title":"旧題","author":"著者","title_reading":"キュウダイ","author_reading":"チョシャ","isbn":"9784062157407","notes":"感想","readings":"2026-01-01||123","pages":150,"extra":9007199254740993}`)
	data, err := Edit(input, Change{ID: &id, Day: day, Page: 55})
	if err != nil {
		t.Fatal(err)
	}
	for _, pages := range []int{55, 100, 0} {
		out, err := Edit(data, Change{ID: &id, Day: day, Details: &Details{Title: "新題", Author: "著者", Pages: pages}})
		if err != nil {
			t.Fatal(err)
		}
		books, err := Read(out)
		if err != nil || len(books) != 1 {
			t.Fatal(books, err)
		}
		b := books[0]
		if b.Status != 1 || b.Page != 55 || b.Pages != pages || b.Title != "新題" || b.TitleReading != "" || b.AuthorReading != "チョシャ" || b.ISBN != "9784062157407" {
			t.Fatal(b)
		}
		if !bytes.Equal(part(t, out, "reading_log.backup"), part(t, data, "reading_log.backup")) {
			t.Fatal("changed reading log")
		}
		var row fields
		if json.Unmarshal(part(t, out, "books.backup"), &row) != nil || string(row["notes"]) != `"感想"` || string(row["extra"]) != "9007199254740993" || string(row["readings"]) != `"2026-01-01||123"` {
			t.Fatal("changed unrelated fields")
		}
	}
	for _, c := range []Change{
		{ID: &id, Details: &Details{Title: "本", Pages: 54}},
		{ID: &id, Details: &Details{Title: "　"}},
		{ID: &id, Details: &Details{Title: "本"}, Finish: "today"},
		{Details: &Details{Title: "本"}},
	} {
		c.Day = day
		if _, err := Edit(data, c); err == nil {
			t.Fatal("invalid correction accepted")
		}
	}
}

func TestDetailsOfFinishedBook(t *testing.T) {
	id := 1
	data := fixture(t, "5", `{"id":1,"title":"題","author":"","status":0,"readings":"|2026-01-01|"}`)
	out, err := Edit(data, Change{ID: &id, Day: "2026-12-16", Details: &Details{Title: "題", Author: "著者"}})
	if err != nil {
		t.Fatal(err)
	}
	books, err := Read(out)
	if err != nil || books[0].Status != 0 || books[0].Author != "著者" || !bytes.Contains(part(t, out, "books.backup"), []byte("|2026-01-01|")) {
		t.Fatal(books, err)
	}
}
