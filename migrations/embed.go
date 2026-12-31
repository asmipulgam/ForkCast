// Package migrations embeds the SQL files so tests can run them.
package migrations

import "embed"

//go:embed *.sql
var FS embed.FS