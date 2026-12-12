// Package imagetool embeds the verified release for the target platform.
package imagetool

import (
	"embed"
	"strings"

	"usegoodai-quick-connect/connect"
)

// The image tool program build.py places in imagetool/ (see its README).
// Without it the window still works and says the image tool is not bundled.
//
//go:embed *
var imageBundle embed.FS

func Bundled(cacheDir string) *connect.BundledImageTool {
	program, err := imageBundle.ReadFile("program")
	if err != nil {
		return nil
	}
	release, _ := imageBundle.ReadFile("VERSION")
	sum, _ := imageBundle.ReadFile("SHA256")
	return &connect.BundledImageTool{
		Program:  program,
		Release:  strings.TrimSpace(string(release)),
		SHA256:   strings.TrimSpace(string(sum)),
		CacheDir: cacheDir,
	}
}
