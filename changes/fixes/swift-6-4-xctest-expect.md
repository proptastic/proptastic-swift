- **On Swift 6.4, a failing `#expect` in an XCTest property isn't called lost.** The failure told
  you to use an `XCTAssert…` or a throw, as the test would pass otherwise. From 6.4 it fails, so
  the advice is left out there.
