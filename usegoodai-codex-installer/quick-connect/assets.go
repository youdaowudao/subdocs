package main

import (
	"embed"
	"io/fs"
)

//go:embed frontend/index.html frontend/*.css frontend/app.js frontend/quick.js frontend/*.png
var embeddedFrontend embed.FS

// frontendFiles is the window's page: plain HTML, CSS and JavaScript with no
// build step.
func frontendFiles() fs.FS {
	files, err := fs.Sub(embeddedFrontend, "frontend")
	if err != nil {
		panic(err)
	}
	return files
}
