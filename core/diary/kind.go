package diary

// The kinds of works, in the order they are shown and offered
const (
	KindMovie = "movie" // 映画, animated ones too
	KindDrama = "drama" // ドラマ: series that aren't animation
	KindAnime = "anime" // アニメ: animated series, OVA and ONA
	KindOther = "other" // そのほか: stage, variety, live and the rest
)

// Kinds are the kinds a work can be given, in the order they are offered
var Kinds = []string{KindMovie, KindDrama, KindAnime, KindOther}

// "series", which v2.13.0-ja.39 gave works found on Wikidata that aren't
// films, before kinds were told apart
const kindSeries = "series"

// Kind is the kind a work is shown as. Kinds of Kinds are as they are;
// "series" is an anime when the work has a MyAnimeList ID, else a drama;
// any other value, such as one of a later version, is shown as other. The
// value stored isn't changed by this.
func Kind(work Row) string {
	kind := trim(text(work, "kind"))
	for _, k := range Kinds {
		if kind == k {
			return k
		}
	}
	if kind == kindSeries {
		ids, _ := work["external_ids"].(map[string]any)
		if mal, _ := ids["mal"].(string); !Blank(mal) {
			return KindAnime
		}
		return KindDrama
	}
	return KindOther
}

// Episodic tells if a work is watched by episodes, so that entries of it
// aren't counted as seeing it again: dramas and anime
func Episodic(work Row) bool {
	kind := Kind(work)
	return kind == KindDrama || kind == KindAnime
}
