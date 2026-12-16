package backup

import (
	"archive/zip"
	"bytes"
	"io"
	"testing"
)

func fixture(t *testing.T, version, records string) []byte {
	t.Helper()
	var b bytes.Buffer
	z := zip.NewWriter(&b)
	for name, text := range map[string]string{"info.txt": "App version: test\nBackup version: " + version, "books.backup": records} {
		f, err := z.Create(name)
		if err != nil {
			t.Fatal(err)
		}
		if _, err = io.WriteString(f, text); err != nil {
			t.Fatal(err)
		}
	}
	if err := z.Close(); err != nil {
		t.Fatal(err)
	}
	return b.Bytes()
}

func TestRead(t *testing.T) {
	for _, sep := range []string{"@@@@@", "|||||"} {
		raw := `{"id":1,"title":"雪国","author":"川端","notes":"}@@@@@{","status":1,"current_page":21,"pages":90}` + sep + `{"id":2,"deleted":1}` + sep + `{"id":3,"title":"本","author":"","status":2,"tags":"小説|||||ほしい"}`
		result, err := Read(fixture(t, "5", raw))
		if err != nil || len(result) != 2 || result[0].Page != 21 || result[0].Title != "雪国" || !result[1].Wanted {
			t.Fatal(result, err)
		}
	}
}

func TestReject(t *testing.T) {
	const good = `{"id":1,"title":"雪国","author":"川端","status":1}`
	for _, data := range [][]byte{
		nil, fixture(t, "4", good), fixture(t, "5", ""),
		fixture(t, "5", good+"@@@@@"+good), fixture(t, "5", good+"@@@@@bad"),
		fixture(t, "5", `{"id":1,"title":"雪国","author":"川端","status":99}`),
		fixture(t, "5", `{"id":1,"title":"雪国","author":"川端"}`),
		fixture(t, "5", `{"id":1,"status":1}`),
	} {
		if _, err := Read(data); err == nil {
			t.Fatal("invalid backup accepted")
		}
	}
}

func TestCatalogSearchFields(t *testing.T) {
	const raw = `{"id":1,"title":"本","title_reading":"ホン","author":"作家","author_reading":"サッカ","isbn":"4101001545","status":2}`
	books, err := Read(fixture(t, "5", raw))
	if err != nil || len(books) != 1 || books[0].TitleReading != "ホン" || books[0].AuthorReading != "サッカ" || books[0].ISBN != "4101001545" {
		t.Fatal(books, err)
	}
}
