package diary

import (
	"encoding/json"
	"errors"
	"os"
	"reflect"
	"testing"
)

type cases struct {
	Validation []struct {
		Name    string  `json:"name"`
		Works   []Work  `json:"works"`
		Entries []Entry `json:"entries"`
		Error   string  `json:"error"`
	} `json:"validation"`
	Summaries []struct {
		Name    string  `json:"name"`
		Entries []Entry `json:"entries"`
		Expect  Summary `json:"expect"`
	} `json:"summaries"`
	Timeline []struct {
		Name    string   `json:"name"`
		Entries []Entry  `json:"entries"`
		Order   []string `json:"order"`
	} `json:"timeline"`
}

func load(t *testing.T) cases {
	t.Helper()
	data, err := os.ReadFile("../testdata/diary.json")
	if err != nil {
		t.Fatal(err)
	}
	var c cases
	if err := json.Unmarshal(data, &c); err != nil {
		t.Fatal(err)
	}
	if len(c.Validation) == 0 || len(c.Summaries) == 0 || len(c.Timeline) == 0 {
		t.Fatal("no cases")
	}
	return c
}

func TestValidate(t *testing.T) {
	for _, tc := range load(t).Validation {
		err := Validate(tc.Works, tc.Entries)
		code := ""
		var e *Error
		if errors.As(err, &e) {
			code = e.Code
		} else if err != nil {
			t.Fatalf("%s: unexpected error %v", tc.Name, err)
		}
		if code != tc.Error {
			t.Errorf("%s: got %q, want %q", tc.Name, code, tc.Error)
		}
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

func TestTimeline(t *testing.T) {
	for _, tc := range load(t).Timeline {
		var got []string
		for _, e := range Timeline(tc.Entries) {
			got = append(got, e.ID)
		}
		if !reflect.DeepEqual(got, tc.Order) {
			t.Errorf("%s: got %v, want %v", tc.Name, got, tc.Order)
		}
		// the order doesn't depend on the order entries come in
		reversed := append([]Entry(nil), tc.Entries...)
		for i, j := 0, len(reversed)-1; i < j; i, j = i+1, j-1 {
			reversed[i], reversed[j] = reversed[j], reversed[i]
		}
		got = got[:0]
		for _, e := range Timeline(reversed) {
			got = append(got, e.ID)
		}
		if !reflect.DeepEqual(got, tc.Order) {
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
