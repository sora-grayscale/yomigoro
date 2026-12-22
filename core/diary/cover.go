package diary

import "regexp"

var coverName = regexp.MustCompile(`^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$`)

// OwnCover is the name of the picture the user chose as the cover of a work
// (自分の表紙), "" if there is none. The picture is <name>.jpg, in the folder
// diary_covers of a backup. A name of another form is taken for none: it
// would be a path to a file that isn't a cover.
func OwnCover(w Row) string {
	name, _ := w["cover"].(string)
	if !coverName.MatchString(name) {
		return ""
	}
	return name
}
