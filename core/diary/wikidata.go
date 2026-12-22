package diary

import (
	"encoding/json"
	"regexp"
	"sort"
	"strconv"
	"strings"
)

// Works found on Wikidata: which items are works the diary records, how
// they rank for a title typed, and how an item becomes a work. Clients
// fetch the items (wbgetentities, labels, aliases, claims and sitelinks in
// ja and en) and the labels of directors; these rules don't do HTTP.

// WikidataKinds are the classes (P31) of the items looked for, with the
// kind of work each is. Items of other classes, such as novels, songs or
// people, are not works of the diary. Subclasses aren't followed, so each
// is listed. Animation isn't always in the class: an anime may be only a
// television series, which WikidataKind looks into further.
var WikidataKinds = map[string]string{
	"Q11424":     KindMovie, // film
	"Q24862":     KindMovie, // short film
	"Q202866":    KindMovie, // animated film
	"Q20650540":  KindMovie, // anime film
	"Q93204":     KindMovie, // documentary film
	"Q506240":    KindMovie, // television film
	"Q229390":    KindMovie, // 3D film
	"Q5398426":   KindDrama, // television series
	"Q1259759":   KindDrama, // miniseries
	"Q526877":    KindDrama, // web series
	"Q3464665":   KindDrama, // television series season
	"Q63952888":  KindAnime, // anime television series
	"Q1107":      KindAnime, // anime
	"Q100269041": KindAnime, // anime television series season
	"Q220898":    KindAnime, // original video animation
	"Q1047299":   KindAnime, // original net animation
	"Q581714":    KindAnime, // animated series
	"Q117467246": KindAnime, // animated television series
}

// which kind wins when an item is of classes of more than one
var wikidataKindOrder = []string{KindMovie, KindAnime, KindDrama}

// WikidataIDs are the keys of external_ids for properties of an item
var WikidataIDs = []struct{ Property, Key string }{
	{"P345", "imdb"},
	{"P4947", "tmdb_movie"},
	{"P4983", "tmdb_tv"},
	{"P7222", "eigacom"},
	{"P2465", "allcinema"},
	{"P2508", "kinenote"},
	{"P2509", "moviewalker"},
	{"P6127", "letterboxd"},
	{"P1874", "netflix"},
	{"P8055", "prime_video"},
	{"P9586", "apple_tv"},
	{"P4086", "mal"},
	{"P8600", "tvmaze"},
}

// The languages of labels read, in order: Japanese, English, and "mul",
// the label for all languages that Wikidata moves names written alike in
// every language to
var wikidataLanguages = []string{"ja", "en", "mul"}

// otherTitle is the title of an item without a Japanese label: its name
// that is the title typed, as it is written there; else its English label,
// or the one for all languages; else the title typed. A title only begun
// isn't taken for the title.
func otherTitle(item Row, typed string) string {
	query := Fold(typed)
	for _, name := range WikidataNames(item) {
		if query != "" && Fold(name) == query {
			return name
		}
	}
	for _, lang := range []string{"en", "mul"} {
		if name := label(item, "labels", lang); !Blank(name) {
			return name
		}
	}
	return trim(typed)
}

// most directors put in creators
const wikidataCreators = 3

func label(item Row, key, lang string) string {
	labels, _ := item[key].(map[string]any)
	l, _ := labels[lang].(map[string]any)
	s, _ := l["value"].(string)
	return s
}

func aliases(item Row, lang string) []string {
	all, _ := item["aliases"].(map[string]any)
	list, _ := all[lang].([]any)
	var out []string
	for _, a := range list {
		if m, ok := a.(map[string]any); ok {
			if s, ok := m["value"].(string); ok {
				out = append(out, s)
			}
		}
	}
	return out
}

// values of a property, the preferred first, deprecated ones left out
func values(item Row, property string) []any {
	claims, _ := item["claims"].(map[string]any)
	list, _ := claims[property].([]any)
	var preferred, normal []any
	for _, c := range list {
		claim, _ := c.(map[string]any)
		snak, _ := claim["mainsnak"].(map[string]any)
		data, _ := snak["datavalue"].(map[string]any)
		v, ok := data["value"]
		if !ok {
			continue
		}
		switch claim["rank"] {
		case "deprecated":
		case "preferred":
			preferred = append(preferred, v)
		default:
			normal = append(normal, v)
		}
	}
	return append(preferred, normal...)
}

func entityID(v any) string {
	m, _ := v.(map[string]any)
	s, _ := m["id"].(string)
	return s
}

// WikidataKind is the kind of work an item is, "" if it isn't one: a
// film, else an anime, else a drama, by all its classes, whatever their
// order. A drama with a MyAnimeList ID (P4086) is an anime, as many anime
// are only television series on Wikidata.
func WikidataKind(item Row) string {
	found := map[string]bool{}
	for _, v := range values(item, "P31") {
		found[WikidataKinds[entityID(v)]] = true
	}
	for _, kind := range wikidataKindOrder {
		if !found[kind] {
			continue
		}
		if kind == KindDrama && len(values(item, "P4086")) > 0 {
			return KindAnime
		}
		return kind
	}
	return ""
}

// wikidataYear is the first year it came out anywhere, 0 if unknown:
// by the publication dates (P577), else, as most series have only that,
// the start (P580). Dates less precise than a year are left out.
func wikidataYear(item Row) int {
	if year := earliestYear(item, "P577"); year > 0 {
		return year
	}
	return earliestYear(item, "P580")
}

func earliestYear(item Row, property string) int {
	year := 0
	for _, v := range values(item, property) {
		m, _ := v.(map[string]any)
		t, _ := m["time"].(string)
		precision, _ := integer(m["precision"])
		if precision < 9 || len(t) < 5 || t[0] != '+' {
			continue
		}
		end := strings.IndexByte(t[1:], '-')
		if end < 0 {
			continue
		}
		y, err := strconv.Atoi(t[1 : end+1])
		if err != nil || y < 1 || y > 9999 {
			continue
		}
		if year == 0 || y < year {
			year = y
		}
	}
	return year
}

// sitelinks counts the Wikipedia articles and other pages about an item.
// A count stands for them too, to keep test cases short.
func sitelinks(item Row) int {
	if n, ok := integer(item["sitelinks"]); ok {
		return n
	}
	m, _ := item["sitelinks"].(map[string]any)
	return len(m)
}

// hasKana tells if s has any hiragana or katakana but ー
func hasKana(s string) bool {
	for _, c := range s {
		if c >= 0x3041 && c <= 0x3096 || c >= 0x30a1 && c <= 0x30fa || c >= 0xff66 && c <= 0xff9d {
			return true
		}
	}
	return false
}

// isKana tells if s is written only in kana, with ー, ・ and spaces
func isKana(s string) bool {
	if Fold(s) == "" {
		return false
	}
	for _, c := range s {
		switch {
		case c >= 0x3041 && c <= 0x3096, c >= 0x30a1 && c <= 0x30fa,
			c >= 0xff66 && c <= 0xff9f, c == 'ー', c == '・', c == ' ', c == '\u3000':
		default:
			return false
		}
	}
	return true
}

// WorkFromWikidata makes the fields of a work from an item: the Japanese
// label as the title, or if there's none another name (see otherTitle); the title in
// its own language as the original title, if that isn't the title; the year it first came out; up to three
// directors, by names (Q-id to labels in ja and en, as wbgetentities
// gives them); a reading only when the item has one, or when the title is
// written without kana and the title typed is a name of it in kana (the
// kana in a title would make most such names short ones, not readings); and the IDs of other sites.
// Returns nil for an item that isn't a work of the diary.
func WorkFromWikidata(item Row, names map[string]any, typed string) Row {
	kind := WikidataKind(item)
	if kind == "" {
		return nil
	}
	work := Row{"kind": kind}
	title := label(item, "labels", "ja")
	japanese := !Blank(title)
	if !japanese {
		title = otherTitle(item, typed)
	}
	work["title"] = title

	// The original title is a title of the work (P1476) unless one of
	// them is the title already, as for most Japanese films. An English
	// label isn't taken for it, as it is often only the English title,
	// unless the item has no Japanese label to take the title from.
	var titles []string
	for _, v := range values(item, "P1476") {
		m, _ := v.(map[string]any)
		if s, _ := m["text"].(string); !Blank(s) {
			titles = append(titles, s)
		}
	}
	if len(titles) == 0 && !japanese {
		titles = append(titles, label(item, "labels", "en"), label(item, "labels", "mul"))
	}
	original := ""
	for _, s := range titles {
		if Fold(s) == Fold(title) {
			original = ""
			break
		}
		if original == "" && !Blank(s) {
			original = s
		}
	}
	if original != "" {
		work["original_title"] = original
	}

	readings := values(item, "P1814")
	if len(readings) > 0 {
		if s, _ := readings[0].(string); !Blank(s) {
			work["title_reading"] = s
		}
	} else if isKana(typed) && !hasKana(title) {
		for _, name := range aliases(item, "ja") {
			if Fold(name) == Fold(typed) {
				work["title_reading"] = trim(typed)
				break
			}
		}
	}

	if year := wikidataYear(item); year > 0 {
		work["year"] = json.Number(strconv.Itoa(year))
	}

	var creators []string
	for _, v := range values(item, "P57") {
		labels, _ := names[entityID(v)].(map[string]any)
		name := ""
		for _, lang := range wikidataLanguages {
			if name = label(Row{"labels": labels}, "labels", lang); !Blank(name) {
				break
			}
		}
		if !Blank(name) && len(creators) < wikidataCreators {
			creators = append(creators, name)
		}
	}
	if len(creators) > 0 {
		work["creators"] = strings.Join(creators, "、")
	}

	ids := map[string]any{}
	if id, _ := item["id"].(string); id != "" {
		ids["wikidata"] = id
	}
	for _, p := range WikidataIDs {
		vs := values(item, p.Property)
		if len(vs) == 0 {
			continue
		}
		if s, ok := vs[0].(string); ok && s != "" {
			ids[p.Key] = s
		}
	}
	work["external_ids"] = ids
	return work
}

// WikidataNames are the names of an item a work in the diary may have as
// its title, reading or original title: the labels and aliases in Japanese,
// then in English, then those for all languages (mul), each once
func WikidataNames(item Row) []string {
	var names []string
	seen := map[string]bool{}
	for _, lang := range wikidataLanguages {
		for _, name := range append([]string{label(item, "labels", lang)}, aliases(item, lang)...) {
			if !Blank(name) && !seen[name] {
				seen[name] = true
				names = append(names, name)
			}
		}
	}
	return names
}

// WikiPage is an article found on Japanese Wikipedia for a title typed:
// its title, and the redirects to it that were found
type WikiPage struct {
	Title string   `json:"title"`
	From  []string `json:"from"`
}

var (
	notWord       = regexp.MustCompile(`[^\p{L}\p{N}\p{M}]+`)
	disambiguator = regexp.MustCompile(`\s*[(（][^()（）]*[)）]\s*$`)
)

func foldedWords(typed string) []string {
	var words []string
	for _, word := range notWord.Split(typed, -1) {
		if folded := Fold(word); folded != "" {
			words = append(words, folded)
		}
	}
	return words
}

// holdsAll tells if a folded name has every one of words, and there are any
func holdsAll(folded string, words []string) bool {
	for _, word := range words {
		if !strings.Contains(folded, word) {
			return false
		}
	}
	return len(words) > 0
}

// isSeason tells if an item is only a season of a series
func isSeason(item Row) bool {
	season := false
	for _, value := range values(item, "P31") {
		class := entityID(value)
		if class == "Q3464665" || class == "Q100269041" {
			season = true
		} else if WikidataKinds[class] != "" {
			return false
		}
	}
	return season
}

// WikipediaHints gives the indexes of the pages that may be about the work
// typed: whose title, or a redirect to it, has every word typed. The rest
// only mention it, or are what the search fell back to.
func WikipediaHints(typed string, pages []WikiPage) []int {
	words := foldedWords(typed)
	hints := []int{}
	for i, page := range pages {
		for _, name := range append([]string{page.Title}, page.From...) {
			if holdsAll(Fold(name), words) {
				hints = append(hints, i)
				break
			}
		}
	}
	return hints
}

// RankWikidata orders the items found for a title typed, by Q-id, leaving
// out those that aren't works. First those with a name (label or alias)
// that is the title typed; then those with one that is a title of hints,
// the articles of Wikipedia about what was typed (see WikipediaHints), in
// their order and without what is in brackets at the end, as in "国宝
// (映画)"; then those with one starting with the title typed; then those
// with one that has every word typed. The rest, which the search found by
// something else, only when there are no others. Within each, seasons of a
// series last, then the more Wikipedia articles first, then the newer,
// then as they came. A season named only as another item is left out, as
// nothing would tell them apart.
func RankWikidata(typed string, items []Row, hints []string) []string {
	query := Fold(typed)
	hinted := map[string]int{}
	for _, hint := range hints {
		folded := Fold(disambiguator.ReplaceAllString(hint, ""))
		if _, ok := hinted[folded]; !ok && folded != "" {
			hinted[folded] = len(hinted)
		}
	}
	exact, begun, holds, rest := -1, len(hinted), len(hinted)+1, len(hinted)+2
	words := foldedWords(typed)
	type ranked struct {
		id          string
		tier, links int
		year, order int
		season      bool
		title       string
	}
	var list []ranked
	seen := map[string]bool{}
	for i, item := range items {
		id, _ := item["id"].(string)
		if id == "" || seen[id] || WikidataKind(item) == "" {
			continue
		}
		seen[id] = true
		tier := rest
		for _, lang := range wikidataLanguages {
			for _, name := range append([]string{label(item, "labels", lang)}, aliases(item, lang)...) {
				folded := Fold(name)
				if folded == "" {
					continue
				}
				at := rest
				if folded == query {
					at = exact
				} else if hint, ok := hinted[folded]; ok {
					at = hint
				} else if strings.HasPrefix(folded, query) {
					at = begun
				} else if holdsAll(folded, words) {
					at = holds
				}
				if at < tier {
					tier = at
				}
			}
		}
		list = append(list, ranked{id, tier, sitelinks(item), wikidataYear(item), i,
			isSeason(item), Fold(label(item, "labels", "ja"))})
	}
	// a season named only as its series is left out below, and what it
	// matched counts for the series
	best := map[string]int{}
	for _, r := range list {
		if tier, ok := best[r.title]; r.season && r.title != "" && (!ok || r.tier < tier) {
			best[r.title] = r.tier
		}
	}
	for i, r := range list {
		if tier, ok := best[r.title]; ok && !r.season && tier < r.tier {
			list[i].tier = tier
		}
	}
	sort.SliceStable(list, func(i, j int) bool {
		a, b := list[i], list[j]
		if a.tier != b.tier {
			return a.tier < b.tier
		}
		if a.season != b.season {
			return b.season
		}
		if a.links != b.links {
			return a.links > b.links
		}
		if a.year != b.year {
			return a.year > b.year
		}
		return a.order < b.order
	})
	titles := map[string]bool{}
	for _, r := range list {
		if !r.season && r.title != "" {
			titles[r.title] = true
		}
	}
	ids := []string{}
	for _, r := range list {
		if r.tier == rest && list[0].tier < rest || r.season && titles[r.title] {
			continue
		}
		ids = append(ids, r.id)
	}
	return ids
}
