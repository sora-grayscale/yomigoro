package backup_test

import (
	"os"
	"testing"

	"yomigoro/core/backup"
)

// The Flutter restore test reads this same browser download. Exercise the
// public API here so changes to the Go decoder cannot silently diverge.
func TestWebExport(t *testing.T) {
	data, err := os.ReadFile("../testdata/web_v5.backup")
	if err != nil {
		t.Fatal(err)
	}
	books, err := backup.Read(data)
	if err != nil {
		t.Fatal(err)
	}
	if len(books) != 2 || books[0].Title != "銀河鉄道の夜" || books[0].Status != 1 || books[0].Page != 55 || books[1].Title != "雪国" || books[1].Status != 2 {
		t.Fatalf("unexpected Web export: %+v", books)
	}
}
