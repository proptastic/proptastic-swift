- **JSON keeps every character on a Mac.** The manifest is read with `JSONDecoder`, as are the
  contract and goldens in the tests: Darwin's `JSONSerialization` drops a U+FEFF that starts a
  string, so a test file's name starting with one changed on a Mac round trip, and the paths
  goldens' `"\u{FEFF}.git"` edge read as `".git"` there.
