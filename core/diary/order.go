package diary

import (
	"slices"
	"sort"
	"strings"
	"time"
)

// Fold makes text typed in Japanese comparable: titles that differ only in
// katakana and hiragana, full and half width, ASCII case, spaces or middle
// dots fold to the same text. Only ASCII is lowercased, so that Go and Dart
// agree on every rune.
func Fold(s string) string {
	var out []rune
	for _, c := range s {
		switch c {
		case ' ', '\t', '\n', '\u3000', '\u30fb', '\uff65', '\u00b7':
			continue
		case '\u301c': // 〜 as ～, which turns to ~
			c = '~'
		case '\u3099': // combining voicing marks as the half width ones
			c = 0xff9e
		case '\u309a':
			c = 0xff9f
		}
		// full width ASCII to half width
		if c >= 0xff01 && c <= 0xff5e {
			c -= 0xfee0
		}
		// half width katakana to full width, voicing marks joined
		if c >= 0xff66 && c <= 0xff9d {
			c = halfKana[c-0xff66]
		} else if (c == 0xff9e || c == 0xff9f) && len(out) > 0 {
			if v, ok := voice(out[len(out)-1], c == 0xff9f); ok {
				out[len(out)-1] = v
				continue
			}
		}
		// katakana to hiragana, ヴ included
		if c >= 0x30a1 && c <= 0x30f6 {
			c -= 0x60
		}
		if c >= 'A' && c <= 'Z' {
			c += 'a' - 'A'
		}
		out = append(out, c)
	}
	return string(out)
}

// ｦ to ﾝ as full width katakana
var halfKana = []rune("ヲァィゥェォャュョッーアイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン")

// voice gives the hiragana with a voicing mark, or with a half one if semi
func voice(kana rune, semi bool) (rune, bool) {
	if !semi && kana == 'う' {
		return 'ゔ', true
	}
	// か to ぢ, then つ, て and と
	isKa := (kana >= 'か' && kana <= 'ぢ' && kana%2 == 1) ||
		(kana >= 'つ' && kana <= 'ど' && kana%2 == 0)
	isHa := kana >= 'は' && kana <= 'ぽ' && (kana-'は')%3 == 0
	switch {
	case !semi && (isKa || isHa):
		return kana + 1, true
	case semi && isHa:
		return kana + 2, true
	}
	return 0, false
}

// Ordinals numbers the viewings of each work, the oldest 1, by entry ID.
// Notes and entries of unknown types have no number.
func Ordinals(entries []Row) map[string]int {
	counts := map[string]int{}
	numbers := map[string]int{}
	sorted := Timeline(entries)
	for i := len(sorted) - 1; i >= 0; i-- {
		e := sorted[i]
		if text(e, "type") != Viewing {
			continue
		}
		work := text(e, "work_id")
		counts[work]++
		numbers[text(e, "id")] = counts[work]
	}
	return numbers
}

type workRank struct {
	id      string
	created time.Time
	viewing Row // the newest viewing, nil if unseen
	entry   Row // the newest entry of any type
}

// WorkOrder gives the IDs of works as the works list shows them: the last
// seen first, then the unseen with entries by their newest, then works
// without entries, the newest made first.
func WorkOrder(works, entries []Row) []string {
	ranks := map[string]*workRank{}
	list := make([]*workRank, 0, len(works))
	for _, w := range works {
		created, _ := parseTime(w["created"])
		r := &workRank{id: text(w, "id"), created: created}
		ranks[r.id] = r
		list = append(list, r)
	}
	for _, e := range entries {
		r := ranks[text(e, "work_id")]
		if r == nil {
			continue
		}
		if r.entry == nil || Newer(e, r.entry) {
			r.entry = e
		}
		if text(e, "type") == Viewing && (r.viewing == nil || Newer(e, r.viewing)) {
			r.viewing = e
		}
	}
	group := func(r *workRank) int {
		switch {
		case r.viewing != nil:
			return 0
		case r.entry != nil:
			return 1
		}
		return 2
	}
	sort.SliceStable(list, func(i, j int) bool {
		a, b := list[i], list[j]
		if ga, gb := group(a), group(b); ga != gb {
			return ga < gb
		}
		switch group(a) {
		case 0:
			if text(a.viewing, "id") != text(b.viewing, "id") {
				return Newer(a.viewing, b.viewing)
			}
		case 1:
			if text(a.entry, "id") != text(b.entry, "id") {
				return Newer(a.entry, b.entry)
			}
		}
		if !a.created.Equal(b.created) {
			return a.created.After(b.created)
		}
		return a.id > b.id
	})
	ids := make([]string, len(list))
	for i, r := range list {
		ids[i] = r.id
	}
	return ids
}

// Wanted gives the IDs of the works in the queue to see (観たい), the last
// put there first. A work is put there at the time it is "wanted", and is
// out of it once a viewing is written at that time or later, unless the
// viewing is of a day that was over by then everywhere on Earth: one of
// years ago, added late, doesn't stop the work from being wanted again.
func Wanted(works, entries []Row) []string {
	type want struct {
		id string
		at time.Time
	}
	wants := map[string]want{}
	for _, w := range works {
		if at, ok := parseTime(w["wanted"]); ok {
			wants[text(w, "id")] = want{text(w, "id"), at}
		}
	}
	for _, e := range entries {
		w, ok := wants[text(e, "work_id")]
		if !ok || text(e, "type") != Viewing {
			continue
		}
		created, ok := parseTime(e["created"])
		if !ok || created.Before(w.at) {
			continue
		}
		// local time is 12 hours behind at most
		day := w.at.UTC().Add(-12 * time.Hour).Format("2006-01-02")
		if date := text(e, "date"); date == "" || date >= day[:len(date)] {
			delete(wants, w.id)
		}
	}
	list := make([]want, 0, len(wants))
	for _, w := range wants {
		list = append(list, w)
	}
	sort.Slice(list, func(i, j int) bool {
		if !list[i].at.Equal(list[j].at) {
			return list[i].at.After(list[j].at)
		}
		return list[i].id > list[j].id
	})
	ids := make([]string, len(list))
	for i, w := range list {
		ids[i] = w.id
	}
	return ids
}

// Suggest gives up to limit works for the title typed, by ID. With nothing
// typed: up to two to see, those wanted before others unseen, then the last
// seen, then the other unseen. Otherwise works whose title, reading or
// original title is the text typed come first, then those that start with
// it, then those that have it, each in the order of WorkOrder.
func Suggest(works, entries []Row, typed string, limit int) []string {
	order := WorkOrder(works, entries)
	byID := map[string]Row{}
	for _, w := range works {
		byID[text(w, "id")] = w
	}
	seen := map[string]bool{}
	for _, e := range entries {
		if text(e, "type") == Viewing {
			seen[text(e, "work_id")] = true
		}
	}
	if limit <= 0 {
		return []string{}
	}
	var buckets [3][]string
	query := Fold(typed)
	if query == "" {
		first := Wanted(works, entries)
		for _, id := range order {
			if !seen[id] && !slices.Contains(first, id) {
				first = append(first, id)
			}
		}
		buckets[0] = first[:min(2, len(first))]
	}
	for _, id := range order {
		if query == "" {
			switch {
			case slices.Contains(buckets[0], id):
			case seen[id]:
				buckets[1] = append(buckets[1], id)
			default:
				buckets[2] = append(buckets[2], id)
			}
			continue
		}
		best := -1
		for _, key := range []string{"title", "title_reading", "original_title"} {
			folded := Fold(text(byID[id], key))
			rank := -1
			switch {
			case folded == "":
			case folded == query:
				rank = 0
			case strings.HasPrefix(folded, query):
				rank = 1
			case strings.Contains(folded, query):
				rank = 2
			}
			if rank >= 0 && (best < 0 || rank < best) {
				best = rank
			}
		}
		if best >= 0 {
			buckets[best] = append(buckets[best], id)
		}
	}
	ids := []string{}
	for _, bucket := range buckets {
		for _, id := range bucket {
			if len(ids) == limit {
				return ids
			}
			ids = append(ids, id)
		}
	}
	return ids
}

// Same gives the works whose title, reading or original title is the text
// typed, folded, in the order of WorkOrder: the works a new title would
// duplicate
func Same(works, entries []Row, typed string) []string {
	query := Fold(typed)
	ids := []string{}
	if query == "" {
		return ids
	}
	byID := map[string]Row{}
	for _, w := range works {
		byID[text(w, "id")] = w
	}
	for _, id := range WorkOrder(works, entries) {
		for _, key := range []string{"title", "title_reading", "original_title"} {
			if Fold(text(byID[id], key)) == query {
				ids = append(ids, id)
				break
			}
		}
	}
	return ids
}

// FoldedNotes gives, by note ID, the viewing a note is shown under: of
// the same work and the same day, the newest one written before the note.
// Notes of a month, a year or no date stand on their own.
func FoldedNotes(entries []Row) map[string]string {
	out := map[string]string{}
	for _, note := range entries {
		date := text(note, "date")
		if text(note, "type") != Note || len(date) != 10 {
			continue
		}
		written, _ := parseTime(note["created"])
		var under Row
		for _, v := range entries {
			if text(v, "type") != Viewing || text(v, "date") != date ||
				text(v, "work_id") != text(note, "work_id") {
				continue
			}
			if t, _ := parseTime(v["created"]); t.After(written) {
				continue
			}
			if under == nil || Newer(v, under) {
				under = v
			}
		}
		if under != nil {
			out[text(note, "id")] = text(under, "id")
		}
	}
	return out
}

// Month gives the works of a month ("2026-12") for a calendar: by day
// ("2026-12-21") the works with entries of that day, each once, those seen
// before those only written about, the newest first; and by the month
// itself those of entries whose day isn't known.
func Month(entries []Row, month string) map[string][]string {
	days := map[string][]string{}
	sorted := Timeline(entries)
	for _, seen := range []bool{true, false} {
		for _, e := range sorted {
			date, work := text(e, "date"), text(e, "work_id")
			if len(date) < 7 || date[:7] != month || (text(e, "type") == Viewing) != seen {
				continue
			}
			if !slices.Contains(days[date], work) {
				days[date] = append(days[date], work)
			}
		}
	}
	return days
}

// Months gives the months with entries, the newest first. Entries of a
// year or no date are in none.
func Months(entries []Row) []string {
	months := []string{}
	for _, e := range Timeline(entries) {
		date := text(e, "date")
		if len(date) >= 7 && !slices.Contains(months, date[:7]) {
			months = append(months, date[:7])
		}
	}
	return months
}

// FoundWork is a work found on Wikidata, not in the diary yet, with the
// names it has there
type FoundWork struct {
	Work  Row      `json:"work"`
	Names []string `json:"names"`
}

// itemOf is the item of Wikidata a work is of, "" if none
func itemOf(work Row) string {
	ids, _ := work["external_ids"].(map[string]any)
	item, _ := ids["wikidata"].(string)
	return item
}

// FreshRow is a row of works found to list: Found, the index of one of
// them, or, when Found is -1, Work, the ID of the work in the diary of
// the same item
type FreshRow struct {
	Found int    `json:"found"`
	Work  string `json:"work,omitempty"`
}

// Fresh tells which of found to list under the works of the diary shown,
// in their order. One of an item a work of the diary is of (by the
// "wikidata" of external_ids) is that work, left out when shown or
// listed already. One with a name (its own, its title, original title or
// reading) written alike a title, reading or original title of a work
// shown is left out, as it may be that work, unless that one is of an item
// of its own.
func Fresh(works []Row, shown []string, found []FoundWork) []FreshRow {
	byItem := map[string]string{}
	for _, w := range works {
		if item := itemOf(w); item != "" {
			if _, ok := byItem[item]; !ok {
				byItem[item] = text(w, "id")
			}
		}
	}
	byID := map[string]Row{}
	for _, w := range works {
		byID[text(w, "id")] = w
	}
	listed := map[string]bool{}
	names := map[string]bool{}
	for _, id := range shown {
		listed[id] = true
		// of an item, it is only that: another of its name is a remake
		if itemOf(byID[id]) != "" {
			continue
		}
		for _, key := range []string{"title", "title_reading", "original_title"} {
			if name := Fold(text(byID[id], key)); name != "" {
				names[name] = true
			}
		}
	}
	rows := []FreshRow{}
	for i, f := range found {
		item := itemOf(f.Work)
		if id, ok := byItem[item]; ok && item != "" {
			if !listed[id] {
				listed[id] = true
				rows = append(rows, FreshRow{Found: -1, Work: id})
			}
			continue
		}
		alike := false
		all := append([]string{}, f.Names...)
		for _, key := range []string{"title", "title_reading", "original_title"} {
			all = append(all, text(f.Work, key))
		}
		for _, name := range all {
			if names[Fold(name)] && Fold(name) != "" {
				alike = true
				break
			}
		}
		if !alike {
			rows = append(rows, FreshRow{Found: i})
		}
	}
	return rows
}
