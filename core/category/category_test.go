package category

import (
	"encoding/json"
	"os"
	"testing"
)

func TestOf(t *testing.T) {
	data, err := os.ReadFile("../testdata/category.json")
	if err != nil {
		t.Fatal(err)
	}
	var cases [][2]string
	if err := json.Unmarshal(data, &cases); err != nil {
		t.Fatal(err)
	}
	for _, c := range cases {
		if got := Of(c[0]); got != c[1] {
			t.Errorf("Of(%q) = %q, want %q", c[0], got, c[1])
		}
	}
}
