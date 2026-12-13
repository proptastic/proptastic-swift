- **Coverage probes, for the coverage-guided search to come.** Tests built with sanitizer
  coverage (`-Xfrontend -sanitize=fuzzer -Xfrontend
  -sanitize-coverage=edge,inline-8bit-counters,pc-table,trace-cmp`) count each edge of their
  code and keep what it compares with, through one small C target, proptastic's only unsafe code.
  Only the modules covered count, never proptastic's own, told apart by each function's mangled
  name in the test binary's symbol table, ELF or Mach-O. A build without the flags calls none of
  it and pays nothing.
