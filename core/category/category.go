// Package category tells the kind of a book, as a bookshop would shelve it,
// from the codes libraries gave it.
package category

import (
	"regexp"
	"strings"
)

// The categories, by the names they are kept under.
const (
	Manga      = "manga"
	Children   = "children"
	Novel      = "novel"
	Literature = "literature"
	Business   = "business"
	Tech       = "tech"
	Practical  = "practical"
	Culture    = "culture"
)

var (
	ndcCode   = regexp.MustCompile(`^[A-Z]*(\d{3}(?:\.\d+)?)`)
	children  = regexp.MustCompile(`^Y(?:7|8|17)(?:\D|$)`)
	mook      = regexp.MustCompile(`^Y9[34](?:\D|$)`)
	jaLetters = regexp.MustCompile(`^K[GH]\d`)
	novel     = regexp.MustCompile(`^9\d3`)
	letters   = regexp.MustCompile(`^9`)
	// reportage, and the lives of writers
	aboutLetters = regexp.MustCompile(`^(?:9\d6|910\.26)`)
	business     = regexp.MustCompile(`^(?:159|33|67)`)
	tech         = regexp.MustCompile(`^(?:007|4[0-8]|5[0-8])`)
	practical    = regexp.MustCompile(`^(?:59|498|78|79|8|29)`)
)

// Of returns the category of a book with the codes kept as
// "ndc:913.6;ndlc:KH971;genre:漫画;for:児童", or "" when they tell nothing:
// it isn't guessed.
func Of(codes string) string {
	var ndc, ndlc []string
	manga, forChildren := false, false
	for _, part := range strings.Split(codes, ";") {
		scheme, code, found := strings.Cut(strings.TrimSpace(part), ":")
		if !found {
			continue
		}
		switch scheme {
		case "ndc":
			// 080 and the like are series of all subjects, e.g. 新書
			if m := ndcCode.FindStringSubmatch(code); m != nil && !strings.HasPrefix(m[1], "08") {
				ndc = append(ndc, m[1])
			}
		case "ndlc":
			ndlc = append(ndlc, code)
		case "genre":
			manga = manga || strings.Contains(code, "漫画")
		case "for":
			forChildren = forChildren || code == "児童"
		}
	}
	has := func(codes []string, re *regexp.Regexp) bool {
		for _, code := range codes {
			if re.MatchString(code) {
				return true
			}
		}
		return false
	}
	is := func(prefix string) bool {
		for _, code := range ndc {
			if code == prefix {
				return true
			}
		}
		return false
	}
	for _, code := range ndlc {
		manga = manga || strings.HasPrefix(code, "Y84")
	}

	switch {
	// 726.101 is about manga
	case manga || is("726.1"):
		return Manga
	case forChildren || is("726.6") || has(ndlc, children):
		return Children
	// a guide to a novel has its number
	case has(ndlc, mook):
		return Practical
	case has(ndc, aboutLetters):
		return Culture
	case has(ndc, novel):
		return Novel
	case has(ndc, letters):
		return Literature
	case has(ndc, business):
		return Business
	case has(ndc, practical):
		return Practical
	case has(ndc, tech):
		return Tech
	case len(ndc) > 0:
		return Culture
	// older paperbacks have no NDC
	case has(ndlc, jaLetters):
		return Literature
	}
	return ""
}
