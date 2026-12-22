// Package diary has the rules of the viewing diary: works such as movies,
// and dated entries of seeing them and of what was felt.
// The Flutter app implements the same rules in Dart; both run the cases in
// core/testdata/diary.json. See docs/media-diary.md.
//
// Works and entries are JSON objects as they are in the file, decoded with
// json.Number, so fields this version doesn't know are kept when a row is
// written back.
package diary

import (
	"bytes"
	"encoding/json"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"
	"unicode"
)

// FileName is the diary in a v5 backup archive
const FileName = "diary.backup"

// Version of the diary file this package reads and writes
const Version = 1

// Error codes, the same in Go and Dart
const (
	ErrInvalidJSON        = "invalid_json"
	ErrUnsupportedVersion = "unsupported_version"
	ErrInvalidType        = "invalid_type"
	ErrInvalidID          = "invalid_id"
	ErrDuplicateID        = "duplicate_id"
	ErrEmptyKind          = "empty_kind"
	ErrEmptyTitle         = "empty_title"
	ErrInvalidYear        = "invalid_year"
	ErrInvalidTime        = "invalid_time"
	ErrUnknownWork        = "unknown_work"
	ErrEmptyType          = "empty_type"
	ErrInvalidDate        = "invalid_date"
	ErrInvalidRating      = "invalid_rating"
	ErrEmptyEntry         = "empty_entry"
)

// Entry types this version knows. Other types are kept, and are neither
// viewings nor notes.
const (
	Viewing = "viewing"
	Note    = "note"
)

// Error is a broken rule, with the ID of the record that breaks it
type Error struct {
	Code string
	ID   any
}

func (e *Error) Error() string { return e.Code }

// Row is a work or an entry
type Row = map[string]any

// File is the content of diary.backup
type File struct {
	Works   []Row
	Entries []Row
}

var (
	idPattern = regexp.MustCompile(`^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$`)
	// the day of the month is checked with ValidDate
	timePattern = regexp.MustCompile(`^(\d{4}-(0[1-9]|1[0-2])-\d{2})T([01]\d|2[0-3]):[0-5]\d:[0-5]\d(\.\d{1,6})?(Z|[+-]([01]\d|2[0-3]):[0-5]\d)$`)
	datePattern = regexp.MustCompile(`^\d{4}(-\d{2}(-\d{2})?)?$`)
)

var workTexts = []string{"kind", "title", "title_reading", "original_title", "creators"}
var entryTexts = []string{"type", "date", "text", "part", "place", "with_whom"}

// Parse reads and checks a diary file
func Parse(data []byte) (*File, error) {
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
	if v, ok := integer(object["version"]); !ok || v != Version {
		return nil, &Error{ErrUnsupportedVersion, nil}
	}
	rows := func(key string) ([]Row, error) {
		list, ok := object[key].([]any)
		if !ok {
			return nil, &Error{ErrInvalidType, nil}
		}
		result := make([]Row, 0, len(list))
		for _, item := range list {
			row, ok := item.(map[string]any)
			if !ok {
				return nil, &Error{ErrInvalidType, nil}
			}
			result = append(result, row)
		}
		return result, nil
	}
	works, err := rows("works")
	if err != nil {
		return nil, err
	}
	entries, err := rows("entries")
	if err != nil {
		return nil, err
	}
	if err := Validate(works, entries); err != nil {
		return nil, err
	}
	return &File{works, entries}, nil
}

// integer is a JSON number without a fraction or an exponent
func integer(v any) (int, bool) {
	n, ok := v.(json.Number)
	if !ok {
		return 0, false
	}
	i, err := strconv.Atoi(n.String())
	return i, err == nil
}

func text(row Row, key string) string {
	s, _ := row[key].(string)
	return s
}

// Blank tells if s has only white space, a byte order mark counted as one
func Blank(s string) bool {
	return trim(s) == ""
}

// trim takes white space and byte order marks off both ends, as trim()
// in Dart does
func trim(s string) string {
	return strings.TrimFunc(s, func(r rune) bool {
		return unicode.IsSpace(r) || r == '\uFEFF'
	})
}

// ValidID tells if id is a UUID in lowercase with hyphens
func ValidID(id any) bool {
	s, ok := id.(string)
	return ok && idPattern.MatchString(s)
}

// ValidDate tells if date is a day, a month or a year that exists:
// 2026-12-21, 2026-12 or 2026
func ValidDate(date string) bool {
	if !datePattern.MatchString(date) {
		return false
	}
	layout := map[int]string{4: "2006", 7: "2006-01", 10: "2006-01-02"}[len(date)]
	_, err := time.Parse(layout, date)
	return err == nil
}

func parseTime(v any) (time.Time, bool) {
	s, ok := v.(string)
	if !ok {
		return time.Time{}, false
	}
	m := timePattern.FindStringSubmatch(s)
	if m == nil || !ValidDate(m[1]) {
		return time.Time{}, false
	}
	t, err := time.Parse(time.RFC3339Nano, s)
	return t, err == nil
}

// Rating of an entry from 1 to 50 (stars times 10); 0 without one
func Rating(entry Row) (int, error) {
	v := entry["rating"]
	if v == nil {
		return 0, nil
	}
	if _, ok := v.(json.Number); !ok {
		return 0, &Error{ErrInvalidType, entry["id"]}
	}
	r, ok := integer(v)
	if !ok || r < 1 || r > 50 {
		return 0, &Error{ErrInvalidRating, entry["id"]}
	}
	return r, nil
}

func checkTexts(row Row, keys []string) error {
	for _, key := range keys {
		if v := row[key]; v != nil {
			if _, ok := v.(string); !ok {
				return &Error{ErrInvalidType, row["id"]}
			}
		}
	}
	return nil
}

func checkTimes(row Row) error {
	for _, key := range []string{"created", "updated"} {
		if _, ok := parseTime(row[key]); !ok {
			return &Error{ErrInvalidTime, row["id"]}
		}
	}
	return nil
}

func checkWork(w Row) error {
	id := w["id"]
	if err := checkTexts(w, workTexts); err != nil {
		return err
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
	if v := w["wanted"]; v != nil {
		if _, ok := parseTime(v); !ok {
			return &Error{ErrInvalidTime, id}
		}
	}
	return checkTimes(w)
}

func checkEntry(e Row, works map[string]bool) error {
	id := e["id"]
	if err := checkTexts(e, entryTexts); err != nil {
		return err
	}
	if workID, _ := e["work_id"].(string); !works[workID] {
		return &Error{ErrUnknownWork, id}
	}
	kind := text(e, "type")
	if Blank(kind) {
		return &Error{ErrEmptyType, id}
	}
	if date := text(e, "date"); date != "" && !ValidDate(date) {
		return &Error{ErrInvalidDate, id}
	}
	rating, err := Rating(e)
	if err != nil {
		return err
	}
	if kind == Note && Blank(text(e, "text")) && rating == 0 {
		return &Error{ErrEmptyEntry, id}
	}
	return checkTimes(e)
}

// Validate checks works and entries together, the way they are restored.
// One broken row stops the whole diary.
func Validate(works, entries []Row) error {
	ids := map[string]bool{}
	workIDs := map[string]bool{}
	addID := func(row Row) error {
		id := row["id"]
		if !ValidID(id) {
			return &Error{ErrInvalidID, id}
		}
		if ids[id.(string)] {
			return &Error{ErrDuplicateID, id}
		}
		ids[id.(string)] = true
		return nil
	}
	for _, w := range works {
		if err := addID(w); err != nil {
			return err
		}
		workIDs[w["id"].(string)] = true
		if err := checkWork(w); err != nil {
			return err
		}
	}
	for _, e := range entries {
		if err := addID(e); err != nil {
			return err
		}
		if err := checkEntry(e, workIDs); err != nil {
			return err
		}
	}
	return nil
}

// Newer tells if entry a comes after entry b: by date, where undated is
// the oldest and dates are compared as text, then by the time it was
// written, then by ID so that the order is always the same.
// Entries are expected to be valid.
func Newer(a, b Row) bool {
	if da, db := text(a, "date"), text(b, "date"); da != db {
		return da > db
	}
	ta, _ := parseTime(a["created"])
	tb, _ := parseTime(b["created"])
	if !ta.Equal(tb) {
		return ta.After(tb)
	}
	return text(a, "id") > text(b, "id")
}

// Timeline sorts entries newest first
func Timeline(entries []Row) []Row {
	sorted := append([]Row(nil), entries...)
	sort.SliceStable(sorted, func(i, j int) bool { return Newer(sorted[i], sorted[j]) })
	return sorted
}

// Summary is what's shown for a work, worked out from its entries
type Summary struct {
	Times    int     `json:"times"`
	Unseen   bool    `json:"unseen"`
	Rating   *int    `json:"rating"`
	LastDate *string `json:"last_date"`
}

// Summarize works out the summary of one work from its valid entries
func Summarize(entries []Row) Summary {
	var s Summary
	var rated Row
	var last string
	for _, e := range entries {
		if r, _ := Rating(e); r > 0 && (rated == nil || Newer(e, rated)) {
			rated = e
		}
		if text(e, "type") != Viewing {
			continue
		}
		s.Times++
		if date := text(e, "date"); date > last {
			last = date
		}
	}
	s.Unseen = s.Times == 0
	if rated != nil {
		r, _ := Rating(rated)
		s.Rating = &r
	}
	if last != "" {
		s.LastDate = &last
	}
	return s
}
