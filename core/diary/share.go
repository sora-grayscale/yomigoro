package diary

import (
	"regexp"
	"sort"
)

// Shared is all that friends are told of a work. It is built anew from the
// diary, never copied from a row, so that nothing else can come along: not
// what was felt, where or with whom it was seen, the part, which anything
// can be written in, or a rating given in a note.
type Shared struct {
	Title    string `json:"title"`
	Kind     string `json:"kind"`
	Year     int    `json:"year,omitempty"`
	Wikidata string `json:"wikidata,omitempty"`
	Viewed   bool   `json:"viewed,omitempty"`
	Date     string `json:"date,omitempty"` // of the newest viewing, as it was written
	Rating   int    `json:"rating,omitempty"`
	Wanted   bool   `json:"wanted,omitempty"`
}

var wikidataItem = regexp.MustCompile(`^Q[1-9][0-9]{0,11}$`)

func item(w Row) string {
	ids, _ := w["external_ids"].(map[string]any)
	id, _ := ids["wikidata"].(string)
	if !wikidataItem.MatchString(id) {
		return ""
	}
	return id
}

// Hidden tells if a work is kept from friends (友達に見せない). A value that
// can't be read hides it too.
func Hidden(w Row) bool {
	v := w["private"]
	return v != nil && v != false
}

// Share gives what friends are told on the day today: the works seen when
// seen is chosen, and the queue to see when wanted is, each saying only what
// was chosen of it. Works kept from friends and those of other kinds, whose
// titles can be personal, aren't in it, nor are works only noted, or viewings
// of days ahead, which are plans.
//
// Those seen come first, the newest first, then the rest of the queue in its
// order: an order by anything not shared would tell of it.
func Share(works, entries []Row, today string, seen, wanted bool) []Shared {
	byID := map[string]Row{}
	for _, w := range works {
		byID[text(w, "id")] = w
	}
	queue := map[string]bool{}
	var queued []string
	if wanted {
		queued = Wanted(works, entries)
		for _, id := range queued {
			queue[id] = true
		}
	}
	newest, rated := map[string]Row{}, map[string]Row{}
	if seen {
		for _, e := range entries {
			id := text(e, "work_id")
			if text(e, "type") != Viewing || text(e, "date") > today {
				continue
			}
			if newest[id] == nil || Newer(e, newest[id]) {
				newest[id] = e
			}
			if r, err := Rating(e); err == nil && r > 0 &&
				(rated[id] == nil || Newer(e, rated[id])) {
				rated[id] = e
			}
		}
	}
	order := []string{}
	for id := range newest {
		order = append(order, id)
	}
	sort.Slice(order, func(i, j int) bool {
		return Newer(newest[order[i]], newest[order[j]])
	})
	for _, id := range queued {
		if newest[id] == nil {
			order = append(order, id)
		}
	}
	list := []Shared{}
	for _, id := range order {
		w := byID[id]
		viewing := newest[id]
		if w == nil || Hidden(w) || Kind(w) == KindOther {
			continue
		}
		s := Shared{
			Title:    trim(text(w, "title")),
			Kind:     Kind(w),
			Wikidata: item(w),
			Wanted:   queue[id],
		}
		if year, ok := integer(w["year"]); ok {
			s.Year = int(year)
		}
		if viewing != nil {
			s.Viewed = true
			s.Date = text(viewing, "date")
			if rated[id] != nil {
				s.Rating, _ = Rating(rated[id])
			}
		}
		list = append(list, s)
	}
	return list
}

// SameShared tells if two works are surely the same: of one item of
// Wikidata, or, when either has none, of one title and year. Without a year
// it isn't sure, as titles are used again.
func SameShared(a, b Shared) bool {
	if a.Wikidata != "" && b.Wikidata != "" {
		return a.Wikidata == b.Wikidata
	}
	return a.Year != 0 && a.Year == b.Year && Fold(a.Title) == Fold(b.Title)
}
