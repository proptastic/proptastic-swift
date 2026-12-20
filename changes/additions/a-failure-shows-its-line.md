- **An XCTest failure shows the line it failed on.** An `XCTAssert…` says
  `XCTAssertEqual failed: ("1") is not equal to ("2")`, the values but not what was asserted. A
  property's failure under XCTest now leads with the line of your test the assertion is on, read
  from its source, then XCTest's own message:
  `↳ XCTAssertEqual(sort(xs).count, xs.count)   SortXCTests.swift:22`. A statement over several
  lines reads as one, and one too wide for the output is cut with `…`. Under Swift Testing,
  `#expect` shows the expression already, so nothing changes there (decision 191).
