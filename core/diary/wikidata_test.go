package diary

import (
	"bytes"
	"encoding/json"
	"os"
	"reflect"
	"testing"
)

// Items in core/testdata/wikidata.json are from Wikidata, trimmed to the
// claims used, with the number of sitelinks for them; Q9000000xx are
// made up for what the real ones don't show.
type wikidataCases struct {
	Items map[string]Row `json:"items"`
	Names map[string]any `json:"names"`
	Rank  []struct {
		Name   string   `json:"name"`
		Typed  string   `json:"typed"`
		Found  []string `json:"found"`
		Hints  []string `json:"hints"`
		Expect []string `json:"expect"`
	} `json:"rank"`
	Hints []struct {
		Name   string     `json:"name"`
		Typed  string     `json:"typed"`
		Pages  []WikiPage `json:"pages"`
		Expect []int      `json:"expect"`
	} `json:"hints"`
	Works []struct {
		Name   string `json:"name"`
		Item   string `json:"item"`
		Typed  string `json:"typed"`
		Expect Row    `json:"expect"`
	} `json:"works"`
	Kinds   map[string]string `json:"kinds"`
	NamesOf []struct {
		Name   string   `json:"name"`
		Item   string   `json:"item"`
		Expect []string `json:"expect"`
	} `json:"names_of"`
}

func loadWikidata(t *testing.T) wikidataCases {
	t.Helper()
	data, err := os.ReadFile("../testdata/wikidata.json")
	if err != nil {
		t.Fatal(err)
	}
	d := json.NewDecoder(bytes.NewReader(data))
	d.UseNumber()
	var c wikidataCases
	if err := d.Decode(&c); err != nil {
		t.Fatal(err)
	}
	if len(c.Rank) == 0 || len(c.Works) == 0 {
		t.Fatal("no cases")
	}
	return c
}

func TestRankWikidata(t *testing.T) {
	c := loadWikidata(t)
	for _, r := range c.Rank {
		var items []Row
		for _, id := range r.Found {
			items = append(items, c.Items[id])
		}
		got := RankWikidata(r.Typed, items, r.Hints)
		if len(got) == 0 && len(r.Expect) == 0 {
			continue
		}
		if !reflect.DeepEqual(got, r.Expect) {
			t.Errorf("%s: got %v, want %v", r.Name, got, r.Expect)
		}
	}
}

func TestWorkFromWikidata(t *testing.T) {
	c := loadWikidata(t)
	for _, w := range c.Works {
		got := WorkFromWikidata(c.Items[w.Item], c.Names, w.Typed)
		if got == nil && w.Expect == nil {
			continue
		}
		// compared as JSON, the order of keys aside
		want, _ := json.Marshal(w.Expect)
		have, _ := json.Marshal(got)
		if !bytes.Equal(want, have) {
			t.Errorf("%s:\n got %s\nwant %s", w.Name, have, want)
		}
	}
}

func TestWikidataNames(t *testing.T) {
	c := loadWikidata(t)
	if len(c.NamesOf) == 0 {
		t.Fatal("no cases")
	}
	for _, n := range c.NamesOf {
		if got := WikidataNames(c.Items[n.Item]); !reflect.DeepEqual(got, n.Expect) {
			t.Errorf("%s: got %v, want %v", n.Name, got, n.Expect)
		}
	}
}

func TestWikidataKinds(t *testing.T) {
	if c := loadWikidata(t); !reflect.DeepEqual(WikidataKinds, c.Kinds) {
		t.Errorf("got %v, want %v", WikidataKinds, c.Kinds)
	}
}

func TestWikipediaHints(t *testing.T) {
	for _, c := range loadWikidata(t).Hints {
		if got := WikipediaHints(c.Typed, c.Pages); !reflect.DeepEqual(got, c.Expect) {
			t.Errorf("%s: got %v, want %v", c.Name, got, c.Expect)
		}
	}
}
