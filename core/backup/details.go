package backup

import (
	"encoding/json"
	"strings"
)

// Details corrects the same edition. IDs, ISBN, subtitle, status, dates,
// reading log and any fields from newer clients remain with the book.
type Details struct {
	Title  string `json:"title"`
	Author string `json:"author"`
	Pages  int    `json:"pages"`
}

func (d Details) apply(book fields, current int) error {
	title, author := strings.TrimSpace(d.Title), strings.TrimSpace(d.Author)
	if title == "" || d.Pages < 0 || (d.Pages > 0 && d.Pages < current) {
		return invalid
	}
	for key, value := range map[string]string{"title": title, "author": author} {
		var old string
		if json.Unmarshal(book[key], &old) != nil {
			return invalid
		}
		if strings.TrimSpace(old) != value {
			book.set(key, value)
			delete(book, key+"_reading")
		}
	}
	if d.Pages == 0 {
		delete(book, "pages")
	} else {
		book.set("pages", d.Pages)
	}
	return nil
}
