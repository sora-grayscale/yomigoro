package diary

import (
	"bytes"
	"encoding/json"
)

// ImportVersion of the file of works to add (works.json in a
// .yomigoro-works.zip), see docs/media-diary.md
const ImportVersion = 1

// ErrInvalidCover is a cover that isn't the name of a file
const ErrInvalidCover = "invalid_cover"

// The fields of a work to add, and of its entries, that are taken; other
// fields are left out, as the file isn't kept
var importTexts = []string{"kind", "title", "title_reading", "original_title", "creators"}
var importEntryTexts = []string{"type", "date", "text", "part", "place", "with_whom"}

// ParseImport reads and checks a file of works to add. The ID of an
// error is the index of the work in the file.
func ParseImport(data []byte) ([]Row, error) {
	d := json.NewDecoder(bytes.NewReader(data))
	d.UseNumber()
	var top any
	if err := d.Decode(&top); err != nil || d.More() {
		return nil, &Error{ErrInvalidJSON, nil}
	}
	object, ok := top.(map[string]any)
	if !ok {
		return nil, &Error{ErrInvalidType, nil}
	}
	if v, ok := integer(object["version"]); !ok || v != ImportVersion {
		return nil, &Error{ErrUnsupportedVersion, nil}
	}
	list, ok := object["works"].([]any)
	if !ok {
		return nil, &Error{ErrInvalidType, nil}
	}
	rows := make([]Row, 0, len(list))
	for i, item := range list {
		row, ok := item.(map[string]any)
		if !ok {
			return nil, &Error{ErrInvalidType, i}
		}
		if err := checkImport(row, i); err != nil {
			return nil, err
		}
		rows = append(rows, row)
	}
	return rows, nil
}

func checkImport(w Row, i int) error {
	id := any(i)
	if err := checkTexts(w, importTexts); err != nil {
		return &Error{ErrInvalidType, id}
	}
	if Blank(text(w, "kind")) {
		return &Error{ErrEmptyKind, id}
	}
	if Blank(text(w, "title")) {
		return &Error{ErrEmptyTitle, id}
	}
	if v := w["year"]; v != nil {
		if _, ok := v.(json.Number); !ok {
			return &Error{ErrInvalidType, id}
		}
		if y, ok := integer(v); !ok || y < 1 || y > 9999 {
			return &Error{ErrInvalidYear, id}
		}
	}
	if v := w["external_ids"]; v != nil {
		ids, ok := v.(map[string]any)
		if !ok {
			return &Error{ErrInvalidType, id}
		}
		for _, value := range ids {
			if _, ok := value.(string); !ok {
				return &Error{ErrInvalidType, id}
			}
		}
	}
	if v := w["cover"]; v != nil {
		s, ok := v.(string)
		if !ok {
			return &Error{ErrInvalidType, id}
		}
		if Blank(s) {
			return &Error{ErrInvalidCover, id}
		}
	}
	if v := w["wanted"]; v != nil {
		if _, ok := v.(bool); !ok {
			return &Error{ErrInvalidType, id}
		}
	}
	if v := w["entries"]; v != nil {
		list, ok := v.([]any)
		if !ok {
			return &Error{ErrInvalidType, id}
		}
		for _, item := range list {
			e, ok := item.(map[string]any)
			if !ok {
				return &Error{ErrInvalidType, id}
			}
			if err := checkTexts(e, importEntryTexts); err != nil {
				return &Error{ErrInvalidType, id}
			}
			if date := text(e, "date"); date != "" && !ValidDate(date) {
				return &Error{ErrInvalidDate, id}
			}
			rating, err := Rating(e)
			if err != nil {
				return &Error{err.(*Error).Code, id}
			}
			kind := text(e, "type")
			if kind == "" {
				kind = Viewing
			}
			if Blank(kind) {
				return &Error{ErrEmptyType, id}
			}
			if kind == Note && Blank(text(e, "text")) && rating == 0 {
				return &Error{ErrEmptyEntry, id}
			}
		}
	}
	return nil
}

// Import is what adding a file of works comes to
type Import struct {
	// Works to save: the new ones, and known ones with fields filled in
	Works []Row
	// Entries to add
	Entries []Row
	// Covers to keep, by work ID: the name of the image in the archive
	Covers map[string]string
	// Added works, and ones that were there already
	Added, Known int
}

// MergeImport adds the works of a file (ParseImport) to a diary. A work
// that is there already, by a shared external ID or by its title and
// year, isn't added again: its entries are, its empty fields are filled
// in, its cover is replaced. A work without entries gets one undated
// viewing, unless it's wanted or the known work was seen already.
// newID gives the IDs of the rows made, the work's first; now is their time.
func MergeImport(works, entries []Row, rows []Row, newID func() string, now string) Import {
	out := Import{Covers: map[string]string{}}
	seen := map[string]bool{}
	for _, e := range entries {
		if text(e, "type") == Viewing {
			seen[text(e, "work_id")] = true
		}
	}
	all := append([]Row{}, works...)
	for _, row := range rows {
		known := findWork(all, row)
		var id string
		if known == nil {
			id = newID()
			work := Row{"id": id, "created": now, "updated": now}
			for _, key := range importTexts {
				if s := text(row, key); !Blank(s) {
					work[key] = trim(s)
				}
			}
			if y, ok := row["year"]; ok && y != nil {
				work["year"] = y
			}
			if ids := externalIDs(row); len(ids) > 0 {
				work["external_ids"] = ids
			}
			if wanted, _ := row["wanted"].(bool); wanted {
				work["wanted"] = now
			}
			all = append(all, work)
			out.Works = append(out.Works, work)
			out.Added++
		} else {
			id = text(known, "id")
			out.Known++
			if filled := fillWork(known, row, now); filled != nil {
				out.Works = append(out.Works, filled)
			}
		}
		if cover := text(row, "cover"); cover != "" {
			out.Covers[id] = cover
		}
		list, given := row["entries"].([]any)
		wanted, _ := row["wanted"].(bool)
		if !given && !wanted && !seen[id] {
			list = []any{map[string]any{}}
		}
		for _, item := range list {
			e := item.(map[string]any)
			entry := Row{"id": newID(), "work_id": id, "type": Viewing,
				"created": now, "updated": now}
			for _, key := range importEntryTexts {
				if s := text(e, key); s != "" && !(key != "date" && Blank(s)) {
					entry[key] = s
				}
			}
			if r, ok := e["rating"]; ok && r != nil {
				entry["rating"] = r
			}
			out.Entries = append(out.Entries, entry)
			if text(entry, "type") == Viewing {
				seen[id] = true
			}
		}
	}
	return out
}

// externalIDs of a row, without blank ones
func externalIDs(row Row) map[string]any {
	ids, _ := row["external_ids"].(map[string]any)
	out := map[string]any{}
	for key, value := range ids {
		if s, ok := value.(string); ok && !Blank(s) && !Blank(key) {
			out[key] = trim(s)
		}
	}
	return out
}

// findWork gives the work a row stands for, if it's there: one with a
// shared external ID, else one with the same title (or reading, or
// original title) whose year doesn't differ
func findWork(works []Row, row Row) Row {
	ids := externalIDs(row)
	for _, w := range works {
		for key, value := range externalIDs(w) {
			if v, ok := ids[key]; ok && v == value {
				return w
			}
		}
	}
	titles := []string{}
	for _, key := range []string{"title", "original_title"} {
		if s := Fold(trim(text(row, key))); s != "" {
			titles = append(titles, s)
		}
	}
	year, hasYear := integer(row["year"])
	for _, w := range works {
		if y, ok := integer(w["year"]); ok && hasYear && y != year {
			continue
		}
		for _, key := range []string{"title", "title_reading", "original_title"} {
			folded := Fold(trim(text(w, key)))
			if folded == "" {
				continue
			}
			for _, t := range titles {
				if t == folded {
					return w
				}
			}
		}
	}
	return nil
}

// fillWork gives the known work with the fields the row has and it
// hasn't, nil when there's nothing to fill in
func fillWork(known, row Row, now string) Row {
	var filled Row
	change := func() {
		if filled == nil {
			filled = Row{}
			for key, value := range known {
				filled[key] = value
			}
			filled["updated"] = now
		}
	}
	for _, key := range importTexts[1:] {
		if s := text(row, key); !Blank(s) && Blank(text(known, key)) {
			change()
			filled[key] = trim(s)
		}
	}
	if y, ok := row["year"]; ok && y != nil && known["year"] == nil {
		change()
		filled["year"] = y
	}
	have := externalIDs(known)
	merged := map[string]any{}
	for key, value := range have {
		merged[key] = value
	}
	for key, value := range externalIDs(row) {
		if _, ok := have[key]; !ok {
			merged[key] = value
		}
	}
	if len(merged) > len(have) {
		change()
		filled["external_ids"] = merged
	}
	return filled
}

// MaxCoverBytes is the largest cover a file of works may carry: a poster
// of 600 pixels wide is well under it, and the grid shows them smaller
const MaxCoverBytes = 2 << 20

// ValidCover tells if data is an image a cover may be: a JPEG, a PNG or a
// WebP of at most MaxCoverBytes. Other formats, and anything larger, are
// refused rather than kept on the phone for good.
func ValidCover(data []byte) bool {
	if len(data) == 0 || len(data) > MaxCoverBytes {
		return false
	}
	switch {
	case len(data) >= 3 && data[0] == 0xff && data[1] == 0xd8 && data[2] == 0xff:
		return true // JPEG
	case len(data) >= 8 && string(data[:8]) == "\x89PNG\r\n\x1a\n":
		return true
	case len(data) >= 12 && string(data[:4]) == "RIFF" && string(data[8:12]) == "WEBP":
		return true
	}
	return false
}

// Match is what a work of a file stands for, shown before it's added
type Match struct {
	// The ID of the work of the diary it is, "" for a new one
	Known string `json:"known"`
	// The place in the file of an earlier work it repeats, -1 for none
	Earlier int `json:"earlier"`
}

// ImportMatches tells, for each work of a file (ParseImport), which work
// of the diary it is, or which earlier work of the file it repeats, by
// the rule of MergeImport
func ImportMatches(works []Row, rows []Row) []Match {
	out := make([]Match, 0, len(rows))
	all := append([]Row{}, works...)
	for i, row := range rows {
		m := Match{Earlier: -1}
		if known := findWork(all, row); known != nil {
			if place, ok := known["#"].(int); ok {
				m.Earlier = place
			} else {
				m.Known = text(known, "id")
			}
		} else {
			// stands in for the work it would be, with its place
			pseudo := Row{"#": i}
			for key, value := range row {
				pseudo[key] = value
			}
			all = append(all, pseudo)
		}
		out = append(out, m)
	}
	return out
}
