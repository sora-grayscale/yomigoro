// Package backup reads and edits Yomigoro v5 archives.
// The archive itself remains the source of truth, including notes and covers.
package backup

import (
	"archive/zip"
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"strings"
	"unicode/utf8"
)

const (
	MaxArchive = 32 << 20
	maxIndex   = 8 << 20
	maxBooks   = 20000
)

type Book struct {
	ID            int    `json:"id"`
	Title         string `json:"title"`
	Subtitle      string `json:"subtitle,omitempty"`
	Author        string `json:"author"`
	TitleReading  string `json:"title_reading,omitempty"`
	AuthorReading string `json:"author_reading,omitempty"`
	ISBN          string `json:"isbn,omitempty"`
	Status        int    `json:"status"`
	Page          int    `json:"current_page,omitempty"`
	Pages         int    `json:"pages,omitempty"`
	Wanted        bool   `json:"wanted,omitempty"`
}

func content(f *zip.File, limit int64) ([]byte, error) {
	if f == nil || f.UncompressedSize64 > uint64(limit) {
		return nil, errors.New("missing or oversized entry")
	}
	r, err := f.Open()
	if err != nil {
		return nil, err
	}
	defer r.Close()
	b, err := io.ReadAll(io.LimitReader(r, limit+1))
	if err != nil {
		return nil, err
	}
	if int64(len(b)) > limit || !utf8.Valid(b) {
		return nil, errors.New("invalid entry")
	}
	return b, nil
}

func Read(data []byte) ([]Book, error) {
	if len(data) > MaxArchive {
		return nil, errors.New("archive too large")
	}
	z, err := zip.NewReader(bytes.NewReader(data), int64(len(data)))
	if err != nil {
		return nil, err
	}
	entries := map[string]*zip.File{}
	for _, f := range z.File {
		if f.Name != "info.txt" && f.Name != "books.backup" {
			continue
		}
		if entries[f.Name] != nil {
			return nil, errors.New("duplicate entry")
		}
		entries[f.Name] = f
	}
	info, err := content(entries["info.txt"], 4096)
	if err != nil {
		return nil, err
	}
	lines := strings.Split(string(info), "\n")
	if len(lines) < 2 || strings.TrimSpace(lines[1]) != "Backup version: 5" {
		return nil, errors.New("unsupported version")
	}
	index, err := content(entries["books.backup"], maxIndex)
	if err != nil {
		return nil, err
	}
	return readBooks(index, nil)
}

func readBooks(index []byte, records *[][]byte) ([]Book, error) {
	books := []Book{}
	ids := map[int]bool{}
	// Decode JSON first so delimiters in notes, tags or titles stay intact.
	dec := json.NewDecoder(bytes.NewReader(index))
	for {
		var row struct {
			Title         *string `json:"title"`
			Author        *string `json:"author"`
			TitleReading  string  `json:"title_reading"`
			AuthorReading string  `json:"author_reading"`
			ISBN          string  `json:"isbn"`
			Status        *int    `json:"status"`
			Subtitle      string  `json:"subtitle"`
			Page          int     `json:"current_page"`
			Pages         int     `json:"pages"`
			ID            *int    `json:"id"`
			Deleted       int     `json:"deleted"`
			Tags          string  `json:"tags"`
		}
		if err := dec.Decode(&row); err != nil {
			return nil, err
		}
		if row.ID == nil || ids[*row.ID] || row.Deleted < 0 || row.Deleted > 1 || len(ids) >= maxBooks {
			return nil, fmt.Errorf("invalid book at %d", dec.InputOffset())
		}
		ids[*row.ID] = true
		if records != nil {
			*records = append(*records, index[:dec.InputOffset()])
		}
		if row.Deleted == 0 {
			if row.Title == nil || row.Author == nil || row.Status == nil || *row.Status < 0 || *row.Status > 3 {
				return nil, errors.New("invalid book fields")
			}
			wanted := *row.Status == 2 && strings.Contains("|||||"+row.Tags+"|||||", "|||||ほしい|||||")
			books = append(books, Book{
				ID: *row.ID, Title: *row.Title, Author: *row.Author, Status: *row.Status, Subtitle: row.Subtitle,
				Page: row.Page, Pages: row.Pages, Wanted: wanted,
				TitleReading: row.TitleReading, AuthorReading: row.AuthorReading, ISBN: row.ISBN,
			})
		}
		rest := bytes.TrimSpace(index[dec.InputOffset():])
		if len(rest) == 0 {
			return books, nil
		}
		if !bytes.HasPrefix(rest, []byte("@@@@@")) && !bytes.HasPrefix(rest, []byte("|||||")) {
			return nil, errors.New("invalid record separator")
		}
		index = rest[5:]
		dec = json.NewDecoder(bytes.NewReader(index))
	}
}
