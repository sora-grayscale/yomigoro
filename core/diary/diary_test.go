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
	OwnCovers []struct {
		Name  string
		Work  Row
		Cover string
	} `json:"own_covers"`
	Files []struct {
		Name  string `json:"name"`
		Text  string `json:"text"`
		Error string `json:"error"`
	} `json:"files"`
}

func TestOwnCover(t *testing.T) {
	for _, c := range load(t).OwnCovers {
		if got := OwnCover(c.Work); got != c.Cover {
			t.Errorf("%s: got %q, want %q", c.Name, got, c.Cover)
		}
	}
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
	if len(c.Validation) == 0 || len(c.Summaries) == 0 || len(c.Timeline) == 0 || len(c.Files) == 0 {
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
