// Package diary has the rules of the viewing diary: works such as movies,
// and dated entries of seeing them and of what was felt.
// The Flutter app implements the same rules in Dart; both run the cases in
// core/testdata/diary.json. See docs/media-diary.md.
package diary

import (
	"encoding/json"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"
)

// File names of the diary in a v5 backup archive
const (
	WorksFile   = "diary_works.backup"
	EntriesFile = "diary_entries.backup"
)

// Error codes, the same in Go and Dart
const (
	ErrInvalidID     = "invalid_id"
	ErrDuplicateID   = "duplicate_id"
	ErrEmptyKind     = "empty_kind"
	ErrEmptyTitle    = "empty_title"
	ErrInvalidYear   = "invalid_year"
	ErrInvalidTime   = "invalid_time"
	ErrUnknownWork   = "unknown_work"
	ErrInvalidDate   = "invalid_date"
	ErrInvalidRating = "invalid_rating"
	ErrEmptyEntry    = "empty_entry"
)

// Error is a broken rule, with the ID of the record that breaks it
type Error struct {
	Code string
	ID   string
}

func (e *Error) Error() string { return e.Code + ": " + e.ID }

// Work is something to see. Fields the app doesn't know yet are kept by
// whoever writes the file, they are not checked here.
type Work struct {
	ID            string            `json:"id"`
	Kind          string            `json:"kind"`
	Title         string            `json:"title"`
	TitleReading  string            `json:"title_reading,omitempty"`
	OriginalTitle string            `json:"original_title,omitempty"`
	Year          *int              `json:"year,omitempty"`
	Creators      string            `json:"creators,omitempty"`
	ExternalIDs   map[string]string `json:"external_ids,omitempty"`
	Created       string            `json:"created"`
	Updated       string            `json:"updated"`
}

// Entry is one viewing or a note written afterwards
type Entry struct {
	ID          string       `json:"id"`
	WorkID      string       `json:"work_id"`
	Date        string       `json:"date,omitempty"`
	Experienced bool         `json:"experienced"`
	Text        string       `json:"text,omitempty"`
	Rating      *json.Number `json:"rating,omitempty"`
	Part        string       `json:"part,omitempty"`
	Place       string       `json:"place,omitempty"`
	WithWhom    string       `json:"with_whom,omitempty"`
	Created     string       `json:"created"`
	Updated     string       `json:"updated"`
}

var (
	idPattern   = regexp.MustCompile(`^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$`)
	timePattern = regexp.MustCompile(`^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,9})?(Z|[+-]\d{2}:\d{2})$`)
	datePattern = regexp.MustCompile(`^\d{4}(-\d{2}(-\d{2})?)?$`)
)

// ValidID tells if id is a UUID in lowercase with hyphens
func ValidID(id string) bool { return idPattern.MatchString(id) }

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

func parseTime(s string) (time.Time, bool) {
	if !timePattern.MatchString(s) {
		return time.Time{}, false
	}
	t, err := time.Parse(time.RFC3339Nano, s)
	return t, err == nil
}

// RatingValue is the rating of an entry, from 1 to 50 (stars times 10)
func (e Entry) RatingValue() (int, bool) {
	if e.Rating == nil {
		return 0, false
	}
	n, err := strconv.Atoi(e.Rating.String())
	return n, err == nil
}

// Validate checks works and entries together, the way they are restored
func Validate(works []Work, entries []Entry) error {
	ids := map[string]bool{}
	workIDs := map[string]bool{}
	addID := func(id string) error {
		if !ValidID(id) {
			return &Error{ErrInvalidID, id}
		}
		if ids[id] {
			return &Error{ErrDuplicateID, id}
		}
		ids[id] = true
		return nil
	}
	times := func(id string, values ...string) error {
		for _, v := range values {
			if _, ok := parseTime(v); !ok {
				return &Error{ErrInvalidTime, id}
			}
		}
		return nil
	}

	for _, w := range works {
		if err := addID(w.ID); err != nil {
			return err
		}
		workIDs[w.ID] = true
		switch {
		case strings.TrimSpace(w.Kind) == "":
			return &Error{ErrEmptyKind, w.ID}
		case strings.TrimSpace(w.Title) == "":
			return &Error{ErrEmptyTitle, w.ID}
		case w.Year != nil && (*w.Year < 1800 || *w.Year > 9999):
			return &Error{ErrInvalidYear, w.ID}
		}
		if err := times(w.ID, w.Created, w.Updated); err != nil {
			return err
		}
	}

	for _, e := range entries {
		if err := addID(e.ID); err != nil {
			return err
		}
		if !workIDs[e.WorkID] {
			return &Error{ErrUnknownWork, e.ID}
		}
		if e.Date != "" && !ValidDate(e.Date) {
			return &Error{ErrInvalidDate, e.ID}
		}
		rating, rated := e.RatingValue()
		if e.Rating != nil && (!rated || rating < 1 || rating > 50) {
			return &Error{ErrInvalidRating, e.ID}
		}
		if !e.Experienced && strings.TrimSpace(e.Text) == "" && !rated {
			return &Error{ErrEmptyEntry, e.ID}
		}
		if err := times(e.ID, e.Created, e.Updated); err != nil {
			return err
		}
	}
	return nil
}

// Newer tells if entry a comes after entry b: by date, where undated is
// the oldest and dates are compared as text, then by the time it was
// written, then by ID so that the order is always the same
func Newer(a, b Entry) bool {
	if a.Date != b.Date {
		return a.Date > b.Date
	}
	ta, _ := parseTime(a.Created)
	tb, _ := parseTime(b.Created)
	if !ta.Equal(tb) {
		return ta.After(tb)
	}
	return a.ID > b.ID
}

// Timeline sorts entries newest first
func Timeline(entries []Entry) []Entry {
	sorted := append([]Entry(nil), entries...)
	sort.SliceStable(sorted, func(i, j int) bool { return Newer(sorted[i], sorted[j]) })
	return sorted
}

// Summary is what's shown for a work, worked out from its entries
type Summary struct {
	Times    int     `json:"times"`
	Wanted   bool    `json:"wanted"`
	Rating   *int    `json:"rating"`
	LastDate *string `json:"last_date"`
}

// Summarize works out the summary of one work from its entries
func Summarize(entries []Entry) Summary {
	var s Summary
	var rated, seen *Entry
	for i := range entries {
		e := &entries[i]
		if _, ok := e.RatingValue(); ok && (rated == nil || Newer(*e, *rated)) {
			rated = e
		}
		if !e.Experienced {
			continue
		}
		s.Times++
		if e.Date != "" && (seen == nil || e.Date > seen.Date) {
			seen = e
		}
	}
	s.Wanted = s.Times == 0
	if rated != nil {
		r, _ := rated.RatingValue()
		s.Rating = &r
	}
	if seen != nil {
		s.LastDate = &seen.Date
	}
	return s
}
