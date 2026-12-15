- **A property under XCTest on a Mac fails once, with its report and rerun line.** Apple's XCTest
  records an assertion that fails off the main thread later, on the main thread, after the try
  has ended, so each failing try and shrink step counted as a failure of its own and proptastic
  saw every try pass: no report, no rerun line. On a Mac a try under XCTest now runs on the main
  thread, where XCTest records its failure at once, so the try fails and only the report counts.
