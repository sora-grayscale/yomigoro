package backup

import (
	"archive/zip"
	"bytes"
	"encoding/json"
	"errors"
	"regexp"
	"strings"
	"time"

	"yomigoro/core/isbn"
)

// A nil ID adds a book. With an ID, edit details or record reading progress.
type Change struct {
	Details *Details `json:"details,omitempty"`
	ISBN    string   `json:"isbn,omitempty"`
	ID      *int     `json:"id"`
	Title   string   `json:"title"`
	Author  string   `json:"author"`
	Pages   int      `json:"pages"`
	Page    int      `json:"page"`
	Day     string   `json:"day"`
	Finish  string   `json:"finish,omitempty"` // "today" or "undated"
}

var invalid = errors.New("invalid shelf change")

type fields map[string]json.RawMessage

func (f fields) set(key string, v any) {
	// Only primitive string and integer values are written here.
	f[key], _ = json.Marshal(v)
}

func updateLog(data []byte, id, from, to int, day string, ids map[int]bool) ([]byte, error) {
	rows := []fields{}
	if data != nil && (json.Unmarshal(data, &rows) != nil || rows == nil) {
		return nil, invalid
	}
	seen := map[struct {
		ID  int
		Day string
	}]bool{}
	var target fields
	for _, row := range rows {
		var key struct {
			ID  int
			Day string
		}
		var a, b *int
		if json.Unmarshal(row["book_id"], &key.ID) != nil || !ids[key.ID] ||
			json.Unmarshal(row["day"], &key.Day) != nil || seen[key] ||
			json.Unmarshal(row["from_page"], &a) != nil || a == nil || json.Unmarshal(row["to_page"], &b) != nil || b == nil {
			return nil, invalid
		}
		if _, err := time.Parse(time.DateOnly, key.Day); err != nil {
			return nil, invalid
		}
		seen[key] = true
		if key.ID == id && key.Day == day {
			target = row
		}
	}
	if target == nil {
		target = fields{}
		target.set("book_id", id)
		target.set("day", day)
		target.set("from_page", from)
		rows = append(rows, target)
	}
	target.set("to_page", to)
	return json.Marshal(rows)
}

// Flutter v5 encodes each reading as start|finish|milliseconds.
// Keep completed readings and close the first open one, including its timer.
func finishToday(book fields, day string) error {
	var history string
	if raw := book["readings"]; raw != nil && string(raw) != "null" {
		if json.Unmarshal(raw, &history) != nil {
			return invalid
		}
	} else {
		var start, end string
		for key, dest := range map[string]*string{"start_date": &start, "finish_date": &end} {
			if raw := book[key]; raw != nil && json.Unmarshal(raw, dest) != nil {
				return invalid
			}
		}
		if start != "" || end != "" {
			history = start + "|" + end + "|"
		}
	}
	date := day + "T00:00:00.000"
	rows := []string{}
	closed := false
	for _, row := range strings.Split(history, ";") {
		if row == "" {
			continue
		}
		parts := strings.Split(row, "|")
		if len(parts) != 3 {
			return invalid
		}
		if !closed && parts[1] == "" {
			if parts[0] > date {
				parts[0] = date
			}
			parts[1] = date
			closed = true
		}
		rows = append(rows, strings.Join(parts, "|"))
	}
	if !closed {
		rows = append(rows, "|"+date+"|")
	}
	book.set("readings", strings.Join(rows, ";"))
	return nil
}

// The user's own covers of the diary (鑑賞記録) are in a folder. No other
// entry may be, as its name would be a path.
var diaryCover = regexp.MustCompile(`^diary_covers/[0-9a-f-]{36}\.jpg$`)

// Edit writes a new archive. Unchanged ZIP entries (including covers, memos
// and challenges) are copied without decompression. The input stays intact.
func Edit(data []byte, c Change) ([]byte, error) {
	if _, err := time.Parse(time.DateOnly, c.Day); err != nil || c.Page < 0 || c.Pages < 0 {
		return nil, invalid
	}
	if c.Finish != "" && (c.Page != 0 || (c.Finish != "today" && c.Finish != "undated")) {
		return nil, invalid
	}
	if c.Details != nil && (c.ID == nil || c.Finish != "" || c.Page != 0 || c.Pages != 0 || c.ISBN != "" || c.Title != "" || c.Author != "") {
		return nil, invalid
	}
	var z *zip.Reader
	var records [][]byte
	var log []byte
	if len(data) > 0 {
		if _, err := Read(data); err != nil {
			return nil, err
		}
		z, _ = zip.NewReader(bytes.NewReader(data), int64(len(data)))
		seen := map[string]bool{}
		for _, f := range z.File {
			if seen[f.Name] || (strings.ContainsAny(f.Name, "/\\") && !diaryCover.MatchString(f.Name)) || !f.Mode().IsRegular() {
				return nil, invalid
			}
			seen[f.Name] = true
			switch f.Name {
			case "books.backup":
				index, err := content(f, maxIndex)
				if err != nil {
					return nil, err
				}
				if _, err = readBooks(index, &records); err != nil {
					return nil, err
				}
			case "reading_log.backup":
				var err error
				log, err = content(f, maxIndex)
				if err != nil {
					return nil, err
				}
			}
		}
	}
	ids := map[int]bool{}
	id, from, pos := 0, 0, -1
	var book fields
	for i, raw := range records {
		var meta struct {
			ID      int
			Status  int
			Deleted int
			Pages   int
			Page    int `json:"current_page"`
		}
		if json.Unmarshal(raw, &meta) != nil {
			return nil, invalid
		}
		ids[meta.ID] = true
		if c.ID == nil {
			if meta.ID >= id {
				id = meta.ID
			}
		} else if *c.ID == meta.ID {
			if meta.Deleted != 0 || (c.Details == nil && meta.Status != 1 && meta.Status != 2) || json.Unmarshal(raw, &book) != nil {
				return nil, invalid
			}
			pos, id, from, c.Pages = i, meta.ID, meta.Page, meta.Pages
		}
	}
	now := time.Now().UTC().Format(time.RFC3339Nano)
	if c.ID == nil {
		if strings.TrimSpace(c.Title) == "" || id >= 2147483647 || len(records) >= maxBooks {
			return nil, invalid
		}
		id++
		ids[id] = true
		pos = len(records)
		records = append(records, nil)
		book = fields{}
		book.set("id", id)
		book.set("title", strings.TrimSpace(c.Title))
		book.set("author", strings.TrimSpace(c.Author))
		if c.ISBN != "" {
			if !isbn.Valid13(c.ISBN) {
				return nil, invalid
			}
			book.set("isbn", c.ISBN)
		}
		book.set("status", 2)
		book.set("date_added", now)
		if c.Pages > 0 {
			book.set("pages", c.Pages)
		}
	} else if pos < 0 || (c.Details == nil && c.Page == from && c.Finish == "") {
		return nil, invalid
	}
	if c.Pages > 0 && c.Page > c.Pages {
		return nil, invalid
	}
	if c.Details != nil {
		if err := c.Details.apply(book, from); err != nil {
			return nil, err
		}
	} else if c.Finish != "" {
		if c.Finish == "today" {
			if err := finishToday(book, c.Day); err != nil {
				return nil, err
			}
		}
		book.set("status", 0)
		delete(book, "current_page")
	} else if c.Page != from {
		var err error
		log, err = updateLog(log, id, from, c.Page, c.Day, ids)
		if err != nil || len(log) > maxIndex {
			return nil, invalid
		}
		book.set("status", 1)
		book.set("current_page", c.Page)
	}
	book.set("date_modified", now)
	encoded, err := json.Marshal(book)
	if err != nil {
		return nil, err
	}
	records[pos] = bytes.ReplaceAll(encoded, []byte("@@@@@"), []byte(`\u0040\u0040\u0040\u0040\u0040`))
	index := bytes.Join(records, []byte("@@@@@"))
	if len(index) > maxIndex {
		return nil, invalid
	}
	var buf bytes.Buffer
	writer := zip.NewWriter(&buf)
	put := func(name string, b []byte) error {
		w, err := writer.Create(name)
		if err != nil {
			return err
		}
		_, err = w.Write(b)
		return err
	}
	if z == nil {
		if err := put("info.txt", []byte("App version: web\nBackup version: 5")); err != nil {
			return nil, err
		}
	} else {
		for _, f := range z.File {
			if f.Name != "books.backup" && f.Name != "reading_log.backup" {
				if err := writer.Copy(f); err != nil {
					return nil, err
				}
			}
		}
	}
	if err := put("books.backup", index); err != nil {
		return nil, err
	}
	if log != nil {
		if err := put("reading_log.backup", log); err != nil {
			return nil, err
		}
	}
	if err := writer.Close(); err != nil {
		return nil, err
	}
	if buf.Len() > MaxArchive {
		return nil, invalid
	}
	return buf.Bytes(), nil
}
