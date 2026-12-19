/// An example a doc comment shows, laid out as the test that runs it: its imports at the top of
/// the file, then a suite of its own holding a test, `example()`, whose body is the example. A
/// macro, a `@Test` or a protocol needs a type's scope, not a function's, so an example with one
/// has its declarations as the suite's and its statements as the test's; and an XCTest case is
/// the file's, as XCTest on Linux finds only a class at the top of its file.
struct Example {
  /// The listing it is.
  let listing: Listing
  /// Its parts, in order.
  let parts: [Part]

  /// `listing`'s example, refused when it declares an extension, which a test's scope can't
  /// hold, or runs nothing: no statement, `@Test` or XCTest case.
  init(_ listing: Listing) throws(Refusal) {
    self.listing = listing
    parts = Part.split(listing.lines)
    if let extended = parts.first(where: { $0.kind == .declaration && $0.declarer == "extension" })
    {
      throw Refusal(
        line: listing.line + extended.first,
        "an example runs in a test, which can't hold an extension: conform where the type is declared"
      )
    }
    guard parts.contains(where: \.runs) else {
      throw Refusal(
        line: listing.line,
        "an example runs something: a statement, a @Test or an XCTest case, not declarations alone")
    }
  }

  /// Whether it needs a type's scope: it declares a macro's type, a `@Test`, a protocol or an
  /// XCTest case.
  var needsSuite: Bool {
    parts.contains { part in
      part.kind == .declaration && (part.lead.hasPrefix("@") || part.declarer == "protocol")
        || part.isCase
    }
  }

  /// Its parts that are the suite's: none, unless it needs a suite.
  var members: [Part] {
    needsSuite ? parts.filter { $0.kind == .declaration && !$0.isCase } : []
  }

  /// Its XCTest cases, which are the file's.
  var cases: [Part] {
    parts.filter(\.isCase)
  }

  /// Its parts that are the test's body, in order.
  var body: [Part] {
    parts.filter { part in
      part.kind == .statement || (part.kind == .declaration && !needsSuite)
    }
  }
}

extension Part {
  /// Whether it's an XCTest case: a class that inherits `PropertyTestCase` or `XCTestCase`.
  var isCase: Bool {
    declarer == "class" && (lead.contains(": PropertyTestCase") || lead.contains(": XCTestCase"))
  }

  /// Whether it runs: it's a statement, a `@Test` or an XCTest case.
  var runs: Bool {
    kind == .statement || (kind == .declaration && lead.hasPrefix("@Test")) || isCase
  }
}
