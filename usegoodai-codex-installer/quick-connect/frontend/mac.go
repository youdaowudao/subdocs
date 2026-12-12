// Package frontend shares the picker between the Windows and Mac windows.
package frontend

import (
	"embed"
	"io/fs"
)

//go:embed mac.html quick.css quick.js mac.js logo.png
var assets embed.FS

type MacFiles struct{}

func (MacFiles) Open(name string) (fs.File, error) {
	if name == "index.html" {
		name = "mac.html"
	}
	return assets.Open(name)
}
