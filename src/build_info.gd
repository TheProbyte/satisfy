extends RefCounted
## Which build this is. CI rewrites this file before every export (BUILD is
## the workflow run number, which only goes up). 0 / "dev" = a local build,
## which never checks for updates.
const BUILD := 0
const SHA := "dev"
