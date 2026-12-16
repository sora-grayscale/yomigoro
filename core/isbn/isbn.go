// Package isbn checks canonical edition identifiers at the archive boundary.
package isbn

import "strings"

// Valid13 accepts only 13 ASCII digits with a book prefix and a valid checksum.
func Valid13(s string) bool {
	if len(s) != 13 || (!strings.HasPrefix(s, "978") && !strings.HasPrefix(s, "979")) {
		return false
	}
	sum := 0
	for i, digit := range s {
		if digit < '0' || digit > '9' {
			return false
		}
		sum += int(digit-'0') * (1 + 2*(i%2))
	}
	return sum%10 == 0
}
