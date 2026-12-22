package diary

import (
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"
)

// The parts read, with full width ASCII made half: the season kept as it
// is, the first of a range, the number, and what is written after it.
var (
	episodeJa = regexp.MustCompile(
		`^((?:第?[0-9]{1,3}(?:期|シーズン)|(?:シーズン|[Ss]eason) ?[0-9]{1,3}|[Ss][0-9]{1,3}) ?)?` +
			`(?:(第?)([0-9]{1,4})[話回]? ?(?:〜|~|-|–|から) ?)?(第?)([0-9]{1,4})([話回])$`)
	episodeEn = regexp.MustCompile(
		`^([Ss][0-9]{1,3} ?[Ee]|[Ee][Pp]\.? ?|[Ee]pisode ?|#)([0-9]{1,4})$`)
)

// NextPart gives the part after one, to offer as the next: 第17話 after
// 第16話, 4話 after 1〜3話, S2E4 after S2E3, 後編 after 前編. It is empty
// for a part that isn't wholly understood, as a wrong one would be written
// in the diary with one press, and after a last one (最終話).
func NextPart(part string) string {
	part = strings.Map(func(c rune) rune {
		switch {
		case c >= 0xff01 && c <= 0xff5e:
			return c - 0xfee0
		case c == 0x3000:
			return ' '
		}
		return c
	}, trim(part))
	if part == "前編" {
		return "後編"
	}
	after := func(digits string) string {
		n, _ := strconv.Atoi(digits)
		if n >= 9999 {
			return ""
		}
		next := strconv.Itoa(n + 1)
		return strings.Repeat("0", max(0, len(digits)-len(next))) + next
	}
	if m := episodeJa.FindStringSubmatch(part); m != nil {
		// S210〜12話: where the season ends can't be told
		if season := m[1]; season != "" && season[len(season)-1] >= '0' &&
			season[len(season)-1] <= '9' &&
			(m[3] != "" && m[2] == "" || m[3] == "" && m[4] == "") {
			return ""
		}
		if m[3] != "" {
			first, _ := strconv.Atoi(m[3])
			last, _ := strconv.Atoi(m[5])
			if first >= last {
				return ""
			}
		}
		next := after(m[5])
		if next == "" {
			return ""
		}
		mark := m[4]
		if mark == "" {
			mark = m[2] // 第1〜3話
		}
		return m[1] + mark + next + m[6]
	}
	if m := episodeEn.FindStringSubmatch(part); m != nil {
		if next := after(m[2]); next != "" {
			return m[1] + next
		}
	}
	return ""
}

// Next gives the part to offer for a work watched by episodes: the one
// after its newest viewing. Only that one is read: with a part it can't
// tell, an older one may lead to an episode already seen. Someone who
// starts again from 第1話 is so offered 第2話. Nothing is offered while the
// newest viewing is of a day after today: one logged today would be older
// than it, and the same part offered again.
func Next(work Row, entries []Row, today string) string {
	part, _ := next(work, entries, today)
	return part
}

func next(work Row, entries []Row, today string) (string, Row) {
	if !Episodic(work) {
		return "", nil
	}
	var newest Row
	for _, e := range entries {
		if text(e, "work_id") == text(work, "id") && text(e, "type") == Viewing &&
			(newest == nil || Newer(e, newest)) {
			newest = e
		}
	}
	if newest == nil || text(newest, "date") > today {
		return "", nil
	}
	return NextPart(text(newest, "part")), newest
}

// Going is a work to go on with and the part to offer
type Going struct {
	ID   string `json:"id"`
	Part string `json:"part"`
}

// GoingDays is how long after its last viewing a work is still gone on with
const GoingDays = 30

// Continuing gives the works to go on with (続きから) on the day today
// ("2026-12-22"), the last seen first: those with a next part whose newest
// viewing is of a known day not over GoingDays ago.
func Continuing(works, entries []Row, today string) []Going {
	day, err := time.Parse("2006-01-02", today)
	if err != nil {
		return []Going{}
	}
	byWork := map[string][]Row{}
	for _, e := range entries {
		id := text(e, "work_id")
		byWork[id] = append(byWork[id], e)
	}
	list := []Going{}
	last := map[string]Row{}
	for _, w := range works {
		id := text(w, "id")
		part, newest := next(w, byWork[id], today)
		if part == "" {
			continue
		}
		seen, err := time.Parse("2006-01-02", text(newest, "date"))
		if err != nil {
			continue
		}
		if days := int(day.Sub(seen).Hours() / 24); days > GoingDays {
			continue
		}
		last[id] = newest
		list = append(list, Going{ID: id, Part: part})
	}
	sort.Slice(list, func(i, j int) bool {
		return Newer(last[list[i].ID], last[list[j].ID])
	})
	return list
}
