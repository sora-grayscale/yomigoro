package diary

import (
	"bytes"
	"encoding/json"
	"errors"
	"os"
	"reflect"
	"testing"
)

type cases struct {
	Validation []struct {
		Name    string `json:"name"`
		Works   []Row  `json:"works"`
		Entries []Row  `json:"entries"`
		Error   string `json:"error"`
	} `json:"validation"`
	Summaries []struct {
		Name    string  `json:"name"`
		Entries []Row   `json:"entries"`
		Expect  Summary `json:"expect"`
	} `json:"summaries"`
	Timeline []struct {
		Name    string   `json:"name"`
		Entries []Row    `json:"entries"`
		Order   []string `json:"order"`
	} `json:"timeline"`
	Fold []struct {
		Text   string `json:"text"`
		Expect string `json:"expect"`
	} `json:"fold"`
	Ordinals []struct {
		Name    string         `json:"name"`
		Entries []Row          `json:"entries"`
		Expect  map[string]int `json:"expect"`
	} `json:"ordinals"`
	WorksOrder []struct {
		Name    string   `json:"name"`
		Works   []Row    `json:"works"`
		Entries []Row    `json:"entries"`
		Order   []string `json:"order"`
	} `json:"works_order"`
	Suggest []struct {
		Name    string   `json:"name"`
		Works   []Row    `json:"works"`
		Entries []Row    `json:"entries"`
		Typed   string   `json:"typed"`
		Limit   int      `json:"limit"`
		Expect  []string `json:"expect"`
	} `json:"suggest"`
	Same []struct {
		Name    string   `json:"name"`
		Works   []Row    `json:"works"`
		Entries []Row    `json:"entries"`
		Typed   string   `json:"typed"`
		Expect  []string `json:"expect"`
	} `json:"same"`
	FoldedNotes []struct {
		Name    string            `json:"name"`
		Entries []Row             `json:"entries"`
		Expect  map[string]string `json:"expect"`
	} `json:"folded_notes"`
	Wanted []struct {
		Name    string   `json:"name"`
		Works   []Row    `json:"works"`
		Entries []Row    `json:"entries"`
		Expect  []string `json:"expect"`
	} `json:"wanted"`
	NextPart []struct {
		Part   string
		Expect string
	} `json:"next_part"`
	Continuing []struct {
		Name    string
		Today   string
		Works   []Row
		Entries []Row
		Expect  []Going
	} `json:"continuing"`
	Share []struct {
		Name    string
		Today   string
		Seen    bool
		Wanted  bool
		Works   []Row
		Entries []Row
		Expect  []Shared
	} `json:"share"`
	SameShared []struct {
		Name   string
		A, B   Shared
		Expect bool
	} `json:"same_shared"`
	Months []struct {
		Name    string              `json:"name"`
		Entries []Row               `json:"entries"`
		Months  []string            `json:"months"`
		Month   string              `json:"month"`
		Days    map[string][]string `json:"days"`
	} `json:"months"`
	Years []struct {
		Name    string
		Works   []Row
		Entries []Row
		Years   []string
		Seen    map[string]YearSeen
	} `json:"years"`
	Fresh []struct {
		Name   string      `json:"name"`
		Works  []Row       `json:"works"`
		Shown  []string    `json:"shown"`
		Found  []FoundWork `json:"found"`
		Expect []FreshRow  `json:"expect"`
	} `json:"fresh"`
	Kinds struct {
		List  []string `json:"list"`
		Works []struct {
			Name     string `json:"name"`
			Work     Row    `json:"work"`
			Kind     string `json:"kind"`
			Episodic bool   `json:"episodic"`
		} `json:"works"`
	} `json:"kinds"`
	Files []struct {
		Name  string `json:"name"`
		Text  string `json:"text"`
		Error string `json:"error"`
	} `json:"files"`
	Imports []struct {
		Name    string   `json:"name"`
		Works   []Row    `json:"works"`
		Entries []Row    `json:"entries"`
		Text    string   `json:"text"`
		IDs     []string `json:"ids"`
		Now     string   `json:"now"`
		Error   string   `json:"error"`
		ErrorID any      `json:"error_id"`
		Expect  *struct {
			Works   []Row             `json:"works"`
			Entries []Row             `json:"entries"`
			Covers  map[string]string `json:"covers"`
			Added   int               `json:"added"`
			Known   int               `json:"known"`
		} `json:"expect"`
	} `json:"imports"`
	ImportCovers []struct {
		Name   string `json:"name"`
		Head   []byte `json:"head"`
		Length int    `json:"length"`
		Expect bool   `json:"expect"`
	} `json:"import_covers"`
	ImportMatches []struct {
		Name   string  `json:"name"`
		Works  []Row   `json:"works"`
		Rows   []Row   `json:"rows"`
		Expect []Match `json:"expect"`
	} `json:"import_matches"`
}

func load(t *testing.T) cases {
	t.Helper()
	data, err := os.ReadFile("../testdata/diary.json")
	if err != nil {
		t.Fatal(err)
	}
	// numbers stay json.Number, as Parse reads them
	d := json.NewDecoder(bytes.NewReader(data))
	d.UseNumber()
	var c cases
	if err := d.Decode(&c); err != nil {
		t.Fatal(err)
	}
	if len(c.Validation) == 0 || len(c.Summaries) == 0 || len(c.Timeline) == 0 || len(c.Files) == 0 || len(c.Imports) == 0 {
		t.Fatal("no cases")
	}
	return c
}

func code(t *testing.T, name string, err error) string {
	t.Helper()
	var e *Error
	if errors.As(err, &e) {
		return e.Code
	}
	if err != nil {
		t.Fatalf("%s: unexpected error %v", name, err)
	}
	return ""
}

func TestValidate(t *testing.T) {
	for _, tc := range load(t).Validation {
		if got := code(t, tc.Name, Validate(tc.Works, tc.Entries)); got != tc.Error {
			t.Errorf("%s: got %q, want %q", tc.Name, got, tc.Error)
		}
	}
}

func TestParse(t *testing.T) {
	for _, tc := range load(t).Files {
		file, err := Parse([]byte(tc.Text))
		if got := code(t, tc.Name, err); got != tc.Error {
			t.Errorf("%s: got %q, want %q", tc.Name, got, tc.Error)
		}
		if err == nil && file == nil {
			t.Errorf("%s: no file", tc.Name)
		}
	}
}

func TestUnknownFieldsAreKept(t *testing.T) {
	text := `{"version":1,"works":[{"id":"a1b2c3d4-0000-4000-8000-000000000001","kind":"movie","title":"t","stage":{"floor":2},"year":2001,"created":"2026-12-21T01:00:00Z","updated":"2026-12-21T01:00:00Z"}],"entries":[]}`
	file, err := Parse([]byte(text))
	if err != nil {
		t.Fatal(err)
	}
	out, err := json.Marshal(file.Works[0])
	if err != nil {
		t.Fatal(err)
	}
	var before, after any
	json.Unmarshal([]byte(text), &before)
	json.Unmarshal(out, &after)
	if !reflect.DeepEqual(before.(map[string]any)["works"].([]any)[0], after) {
		t.Errorf("row changed: %s", out)
	}
}

func TestSummarize(t *testing.T) {
	for _, tc := range load(t).Summaries {
		if got := Summarize(tc.Entries); !reflect.DeepEqual(got, tc.Expect) {
			gotJSON, _ := json.Marshal(got)
			wantJSON, _ := json.Marshal(tc.Expect)
			t.Errorf("%s: got %s, want %s", tc.Name, gotJSON, wantJSON)
		}
	}
}

func ids(rows []Row) []string {
	var result []string
	for _, row := range rows {
		result = append(result, row["id"].(string))
	}
	return result
}

func TestTimeline(t *testing.T) {
	for _, tc := range load(t).Timeline {
		if got := ids(Timeline(tc.Entries)); !reflect.DeepEqual(got, tc.Order) {
			t.Errorf("%s: got %v, want %v", tc.Name, got, tc.Order)
		}
		// the order doesn't depend on the order entries come in
		reversed := append([]Row(nil), tc.Entries...)
		for i, j := 0, len(reversed)-1; i < j; i, j = i+1, j-1 {
			reversed[i], reversed[j] = reversed[j], reversed[i]
		}
		if got := ids(Timeline(reversed)); !reflect.DeepEqual(got, tc.Order) {
			t.Errorf("%s reversed: got %v, want %v", tc.Name, got, tc.Order)
		}
	}
}

func TestValidDate(t *testing.T) {
	for date, want := range map[string]bool{
		"2024-02-29": true, "2026": true, "2026-01": true,
		"2026-00": false, "2026-1-1": false, "26": false, "": false,
		"２０２６": false,
	} {
		if got := ValidDate(date); got != want {
			t.Errorf("ValidDate(%q) = %v", date, got)
		}
	}
}

func TestFold(t *testing.T) {
	for _, c := range load(t).Fold {
		if got := Fold(c.Text); got != c.Expect {
			t.Errorf("Fold(%q) = %q, want %q", c.Text, got, c.Expect)
		}
	}
}

func TestOrdinals(t *testing.T) {
	for _, c := range load(t).Ordinals {
		if got := Ordinals(c.Entries); !reflect.DeepEqual(got, c.Expect) {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Expect)
		}
	}
}

func reversed(rows []Row) []Row {
	out := make([]Row, len(rows))
	for i, r := range rows {
		out[len(rows)-1-i] = r
	}
	return out
}

func TestWorkOrder(t *testing.T) {
	for _, c := range load(t).WorksOrder {
		// the order doesn't depend on the order rows come in
		for _, works := range [][]Row{c.Works, reversed(c.Works)} {
			got := WorkOrder(works, reversed(c.Entries))
			if !reflect.DeepEqual(got, c.Order) {
				t.Errorf("%s: got %v, want %v", c.Name, got, c.Order)
			}
		}
	}
}

func TestSuggest(t *testing.T) {
	for _, c := range load(t).Suggest {
		got := Suggest(c.Works, c.Entries, c.Typed, c.Limit)
		if !reflect.DeepEqual(got, c.Expect) {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Expect)
		}
	}
}

func TestSame(t *testing.T) {
	for _, c := range load(t).Same {
		if got := Same(c.Works, c.Entries, c.Typed); !reflect.DeepEqual(got, c.Expect) {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Expect)
		}
	}
}

func TestFoldedNotes(t *testing.T) {
	for _, c := range load(t).FoldedNotes {
		for _, entries := range [][]Row{c.Entries, reversed(c.Entries)} {
			if got := FoldedNotes(entries); !reflect.DeepEqual(got, c.Expect) {
				t.Errorf("%s: got %v, want %v", c.Name, got, c.Expect)
			}
		}
	}
}

func TestKinds(t *testing.T) {
	c := load(t).Kinds
	if !reflect.DeepEqual(Kinds, c.List) {
		t.Errorf("got %v, want %v", Kinds, c.List)
	}
	for _, w := range c.Works {
		if got := Kind(w.Work); got != w.Kind {
			t.Errorf("%s: got %q, want %q", w.Name, got, w.Kind)
		}
		if got := Episodic(w.Work); got != w.Episodic {
			t.Errorf("%s: episodic got %v, want %v", w.Name, got, w.Episodic)
		}
	}
}

func TestFresh(t *testing.T) {
	for _, c := range load(t).Fresh {
		if got := Fresh(c.Works, c.Shown, c.Found); !reflect.DeepEqual(got, c.Expect) {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Expect)
		}
	}
}

func TestWanted(t *testing.T) {
	for _, c := range load(t).Wanted {
		if got := Wanted(c.Works, c.Entries); !reflect.DeepEqual(got, c.Expect) {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Expect)
		}
	}
}

func TestShare(t *testing.T) {
	for _, c := range load(t).Share {
		got := Share(c.Works, c.Entries, c.Today, c.Seen, c.Wanted)
		if !reflect.DeepEqual(got, c.Expect) {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Expect)
		}
	}
}

func TestSameShared(t *testing.T) {
	for _, c := range load(t).SameShared {
		if got := SameShared(c.A, c.B); got != c.Expect || SameShared(c.B, c.A) != got {
			t.Errorf("%s: got %v", c.Name, got)
		}
	}
}

func TestYears(t *testing.T) {
	for _, c := range load(t).Years {
		if got := Years(c.Entries); !reflect.DeepEqual(got, c.Years) {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Years)
		}
		for year, want := range c.Seen {
			if got := Year(c.Works, c.Entries, year); !reflect.DeepEqual(got, want) {
				t.Errorf("%s %q: got %v, want %v", c.Name, year, got, want)
			}
		}
	}
}

func TestMonths(t *testing.T) {
	for _, c := range load(t).Months {
		if got := Months(c.Entries); !reflect.DeepEqual(got, c.Months) {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Months)
		}
		if got := Month(c.Entries, c.Month); !reflect.DeepEqual(got, c.Days) {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Days)
		}
	}
}

func TestNextPart(t *testing.T) {
	for _, c := range load(t).NextPart {
		if got := NextPart(c.Part); got != c.Expect {
			t.Errorf("%q: got %q, want %q", c.Part, got, c.Expect)
		}
	}
}

func TestContinuing(t *testing.T) {
	for _, c := range load(t).Continuing {
		got := Continuing(c.Works, reversed(c.Entries), c.Today)
		if !reflect.DeepEqual(got, c.Expect) {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Expect)
		}
		for _, w := range c.Works {
			for _, g := range got {
				if g.ID == text(w, "id") && Next(w, c.Entries, c.Today) != g.Part {
					t.Errorf("%s: Next differs", c.Name)
				}
			}
		}
	}
}

func TestImport(t *testing.T) {
	for _, c := range load(t).Imports {
		rows, err := ParseImport([]byte(c.Text))
		code, id := "", any(nil)
		var e *Error
		if errors.As(err, &e) {
			code, id = e.Code, e.ID
		}
		if code != c.Error {
			t.Errorf("%s: error %q, want %q", c.Name, code, c.Error)
			continue
		}
		if c.ErrorID != nil {
			// the place of the work in the file
			want, _ := c.ErrorID.(json.Number).Int64()
			if got, ok := id.(int); !ok || int64(got) != want {
				t.Errorf("%s: error at %v, want %v", c.Name, id, want)
			}
		}
		if c.Expect == nil {
			continue
		}
		next := 0
		newID := func() string {
			id := c.IDs[next]
			next++
			return id
		}
		got := MergeImport(c.Works, c.Entries, rows, newID, c.Now)
		if got.Works == nil {
			got.Works = []Row{}
		}
		if got.Entries == nil {
			got.Entries = []Row{}
		}
		// what is merged must be a valid diary with what was there
		all := append(append([]Row{}, c.Works...), got.Works...)
		if err := Validate(dedupe(all), append(append([]Row{}, c.Entries...), got.Entries...)); err != nil {
			t.Errorf("%s: merged diary invalid: %v", c.Name, err)
		}
		if !reflect.DeepEqual(got.Works, c.Expect.Works) {
			t.Errorf("%s: works %v, want %v", c.Name, got.Works, c.Expect.Works)
		}
		if !reflect.DeepEqual(got.Entries, c.Expect.Entries) {
			t.Errorf("%s: entries %v, want %v", c.Name, got.Entries, c.Expect.Entries)
		}
		if !reflect.DeepEqual(got.Covers, c.Expect.Covers) {
			t.Errorf("%s: covers %v, want %v", c.Name, got.Covers, c.Expect.Covers)
		}
		if got.Added != c.Expect.Added || got.Known != c.Expect.Known {
			t.Errorf("%s: added %d known %d, want %d %d", c.Name, got.Added, got.Known, c.Expect.Added, c.Expect.Known)
		}
	}
}

// dedupe keeps the last row of each ID: a known work that was filled in
// stands for the one it was
func dedupe(rows []Row) []Row {
	last := map[string]int{}
	for i, row := range rows {
		last[text(row, "id")] = i
	}
	out := []Row{}
	for i, row := range rows {
		if last[text(row, "id")] == i {
			out = append(out, row)
		}
	}
	return out
}

func TestValidCover(t *testing.T) {
	for _, c := range load(t).ImportCovers {
		// the first bytes as given, the rest filled up to the length
		data := make([]byte, c.Length)
		copy(data, c.Head)
		if got := ValidCover(data); got != c.Expect {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Expect)
		}
	}
}

func TestImportMatches(t *testing.T) {
	for _, c := range load(t).ImportMatches {
		if got := ImportMatches(c.Works, c.Rows); !reflect.DeepEqual(got, c.Expect) {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Expect)
		}
	}
}
