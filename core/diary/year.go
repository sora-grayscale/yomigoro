package diary

import (
	"slices"
	"strings"
)

// KindSeen is what was seen of a kind of works
type KindSeen struct {
	Kind string `json:"kind"`
	// Works, each once
	Works int `json:"works"`
	// Viewings, which are of episodes for dramas and anime
	Viewings int `json:"viewings"`
}

// RatedWork is a work seen and its rating of that time
type RatedWork struct {
	Work   string `json:"work"`
	Rating int    `json:"rating"`
}

// YearSeen is what was seen in a year
type YearSeen struct {
	// Kinds seen, in the order of Kinds
	Kinds []KindSeen `json:"kinds"`
	// Months has the viewings of each month from January, those whose month
	// is known
	Months [12]int `json:"months"`
	// Rated has the works seen that were given a rating, the best first,
	// then the last seen
	Rated []RatedWork `json:"rated"`
}

// Years are the years with viewings, the newest first
func Years(entries []Row) []string {
	years := []string{}
	for _, e := range Timeline(entries) {
		date := text(e, "date")
		if text(e, "type") == Viewing && date != "" && !slices.Contains(years, date[:4]) {
			years = append(years, date[:4])
		}
	}
	return years
}

// Year is what was seen in a year ("2026"), or at any time when it is "",
// with the viewings of no date. The rating of a work is that of the newest
// entry with one in the year, a note too. Entries are expected to be valid.
func Year(works, entries []Row, year string) YearSeen {
	kinds := map[string]string{}
	for _, w := range works {
		kinds[text(w, "id")] = Kind(w)
	}
	seen := YearSeen{Kinds: []KindSeen{}, Rated: []RatedWork{}}
	count := map[string]*KindSeen{}
	ratings := map[string]int{}
	order := []string{}
	for _, e := range Timeline(entries) {
		date, id := text(e, "date"), text(e, "work_id")
		if !strings.HasPrefix(date, year) || kinds[id] == "" {
			continue
		}
		if rating, _ := Rating(e); rating > 0 && ratings[id] == 0 {
			ratings[id] = rating
		}
		if text(e, "type") != Viewing {
			continue
		}
		kind := count[kinds[id]]
		if kind == nil {
			kind = &KindSeen{Kind: kinds[id]}
			count[kind.Kind] = kind
		}
		kind.Viewings++
		if !slices.Contains(order, id) {
			order = append(order, id)
			kind.Works++
		}
		if len(date) >= 7 {
			seen.Months[int(date[5]-'0')*10+int(date[6]-'0')-1]++
		}
	}
	for _, kind := range Kinds {
		if count[kind] != nil {
			seen.Kinds = append(seen.Kinds, *count[kind])
		}
	}
	for _, id := range order {
		if ratings[id] > 0 {
			seen.Rated = append(seen.Rated, RatedWork{id, ratings[id]})
		}
	}
	slices.SortStableFunc(seen.Rated, func(a, b RatedWork) int { return b.Rating - a.Rating })
	return seen
}
