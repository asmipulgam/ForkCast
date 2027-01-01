// Package seed embeds the starter data so tests can load it.
package seed

import _ "embed"

//go:embed seed.sql
var SQL string

//go:embed dining_hours.sql
var DiningHoursSQL string
