package isbn

import (
	"encoding/json"
	"os"
	"testing"
)

func TestCanonical(t *testing.T) {
	data, err := os.ReadFile("../testdata/isbn.json")
	if err != nil {
		t.Fatal(err)
	}
	var cases [][2]string
	if err := json.Unmarshal(data, &cases); err != nil {
		t.Fatal(err)
	}
	for _, pair := range cases {
		raw, canonical := pair[0], pair[1]
		if Valid13(raw) != (canonical != "" && raw == canonical) || (canonical != "" && !Valid13(canonical)) {
			t.Errorf("unexpected canonical form: %q", pair)
		}
	}
}
