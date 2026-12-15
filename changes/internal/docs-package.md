- **The docs' Swift is a package that runs on Linux and on a Mac.** `docs/` holds every snippet
  proptastic's docs site shows, as tests, and what each property there printed, held exactly, so
  a page never shows Swift that doesn't build and run. CI runs it on Linux and, with Xcode, on
  macOS, and `docs/swift.json` carries it to the site.
