// Test first: paging a list, as the worked example has it at each step, and its refactor.

/// Just enough code for the first property to compile.
public enum Stub {
  // snippet: test-first-stub
  /// How many pages a list of items needs, a number of items to a page.
  public static func pages(_ items: Int32, _ perPage: Int32) -> Int32 {
    0
  }
  // end snippet
}

/// The least code that passes the first pinned example.
public enum Constant {
  /// How many pages a list of items needs, a number of items to a page.
  public static func pages(_ items: Int32, _ perPage: Int32) -> Int32 {
    1
  }
}

/// One page an item: the first property passes, and says too little.
public enum OneEach {
  // snippet: test-first-one-each
  /// How many pages a list of items needs, a number of items to a page.
  public static func pages(_ items: Int32, _ perPage: Int32) -> Int32 {
    items
  }
  // end snippet
}

/// A division, which rounds down.
public enum RoundDown {
  // snippet: test-first-round-down
  /// How many pages a list of items needs, a number of items to a page.
  public static func pages(_ items: Int32, _ perPage: Int32) -> Int32 {
    items / perPage
  }
  // end snippet
}

/// Rounding up by adding first, which overflows.
public enum RoundUp {
  // snippet: test-first-round-up
  /// How many pages a list of items needs, a number of items to a page.
  public static func pages(_ items: Int32, _ perPage: Int32) -> Int32 {
    (items + perPage - 1) / perPage
  }
  // end snippet
}

/// Green: divide, and add a page for what's left over.
public enum Green {
  // snippet: test-first-green
  /// How many pages a list of items needs, a number of items to a page.
  public static func pages(_ items: Int32, _ perPage: Int32) -> Int32 {
    items / perPage + (items % perPage == 0 ? 0 : 1)
  }
  // end snippet
}

/// The refactor: one division, which breaks no items.
public enum Refactor {
  // snippet: test-first-refactor
  /// How many pages a list of items needs, a number of items to a page.
  public static func pages(_ items: Int32, _ perPage: Int32) -> Int32 {
    (items - 1) / perPage + 1
  }
  // end snippet
}

/// The refactor, with no items handled first.
public enum Refactored {
  // snippet: test-first-refactored
  /// How many pages a list of items needs, a number of items to a page.
  public static func pages(_ items: Int32, _ perPage: Int32) -> Int32 {
    if items == 0 { return 0 }
    return (items - 1) / perPage + 1
  }
  // end snippet
}

// snippet: test-first-pages-before
/// The pages a list needs, as the code said it before the refactor.
public func pagesBefore(_ items: Int32, _ perPage: Int32) -> Int32 {
  items / perPage + (items % perPage == 0 ? 0 : 1)
}
// end snippet
