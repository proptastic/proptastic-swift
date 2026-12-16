// Test first: a worked example, and its refactor. Each suite runs the properties against `pages`
// as the page has it at that step.
import Foundation
import Paging
import Proptastic
import Testing

// snippet: test-first-domains
func items() -> some Domain<Int32> {
  integers(Int32.self).atLeast(0).named("items")
}

func perPage() -> some Domain<Int32> {
  integers(Int32.self).atLeast(1).named("perPage")
}
// end snippet

/// The first property's check: every item has a place.
func everyItem(_ pages: Int32, _ items: Int32, _ perPage: Int32) {
  #expect(Int(pages) * Int(perPage) >= Int(items))
}

/// The second property's check: the pages before the last hold fewer than all the items.
func lastPage(_ pages: Int32, _ items: Int32, _ perPage: Int32) {
  #expect(Int(pages - 1) * Int(perPage) < Int(items))
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct StubTests {
  let pages = Stub.pages

  // snippet: test-first-every-item
  @Test func everyItemHasAPlace() async {
    await forAll(items(), perPage()).check { items, perPage in
      let pages = pages(items, perPage)
      let places = Int(pages) * Int(perPage)
      #expect(places >= Int(items))
    }
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct PinnedTests {
  let pages = Stub.pages

  // snippet: test-first-pinned
  @Test func everyItemHasAPlace() async {
    await forAll(items(), perPage())
      .example( /* items */1 as Int32, /* perPage */ 1 as Int32)
      .check { items, perPage in
        let pages = pages(items, perPage)
        let places = Int(pages) * Int(perPage)
        #expect(places >= Int(items))
      }
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct ConstantTests {
  @Test func everyItemHasAPlace() async {
    await forAll(items(), perPage()).example(1, 1).check { items, perPage in
      everyItem(Constant.pages(items, perPage), items, perPage)
    }
  }
}

@Suite struct OneEachTests {
  let pages = OneEach.pages

  @Test func everyItemHasAPlace() async {
    await forAll(items(), perPage()).example(1, 1).example(2, 1).check { items, perPage in
      everyItem(pages(items, perPage), items, perPage)
    }
  }
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct OneEachFailingTests {
  let pages = OneEach.pages

  // snippet: test-first-last-page
  @Test func theLastPageIsNeverEmpty() async {
    await forAll(items(), perPage()).check { items, perPage in
      let pages = pages(items, perPage)
      let beforeTheLast = Int(pages - 1) * Int(perPage)
      #expect(beforeTheLast < Int(items))
    }
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct RoundDownTests {
  @Test func everyItemHasAPlace() async {
    await forAll(items(), perPage()).example(1, 1).example(2, 1).check { items, perPage in
      everyItem(RoundDown.pages(items, perPage), items, perPage)
    }
  }
}

@Suite struct RoundDownPassingTests {
  @Test func theLastPageIsNeverEmpty() async {
    await forAll(items(), perPage()).example(2, 2).check { items, perPage in
      lastPage(RoundDown.pages(items, perPage), items, perPage)
    }
  }
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct RoundUpTests {
  @Test func everyItemHasAPlace() async {
    let pinned = forAll(items(), perPage()).example(1, 1).example(2, 1).example(1, 2)
    await pinned.check { items, perPage in
      everyItem(RoundUp.pages(items, perPage), items, perPage)
    }
  }
}

@Suite struct GreenTests {
  let pages = Green.pages

  // snippet: test-first-green-every-item
  @Test func everyItemHasAPlace() async {
    await forAll(items(), perPage())
      .example( /* items */1 as Int32, /* perPage */ 1 as Int32)
      .example( /* items */2 as Int32, /* perPage */ 1 as Int32)
      .example( /* items */1 as Int32, /* perPage */ 2 as Int32)
      .example( /* items */1 as Int32, /* perPage */ 2147483647 as Int32)
      .check { items, perPage in
        let pages = pages(items, perPage)
        let places = Int(pages) * Int(perPage)
        #expect(places >= Int(items))
      }
  }
  // end snippet

  @Test func theLastPageIsNeverEmpty() async {
    await forAll(items(), perPage()).example(2, 2).check { items, perPage in
      lastPage(pages(items, perPage), items, perPage)
    }
  }
}

@Suite struct RefactorTests {
  @Test func everyItemHasAPlace() async {
    await forAll(items(), perPage())
      .example(1, 1).example(2, 1).example(1, 2).example(1, 2_147_483_647)
      .check { items, perPage in everyItem(Refactor.pages(items, perPage), items, perPage) }
  }
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct RefactorFailingTests {
  let pages = Refactor.pages

  @Test func theLastPageIsNeverEmpty() async {
    await forAll(items(), perPage()).example(2, 2).check { items, perPage in
      lastPage(pages(items, perPage), items, perPage)
    }
  }

  // snippet: test-first-agrees
  @Test func agreesWithTheCodeItReplaces() async {
    await forAll(items(), perPage()).check { items, perPage in
      let before = pagesBefore(items, perPage)
      #expect(pages(items, perPage) == before)
    }
  }
  // end snippet
}

@Suite struct RefactoredTests {
  let pages = Refactored.pages

  @Test func everyItemHasAPlace() async {
    await forAll(items(), perPage())
      .example(1, 1).example(2, 1).example(1, 2).example(1, 2_147_483_647)
      .check { items, perPage in everyItem(pages(items, perPage), items, perPage) }
  }

  // snippet: test-first-refactored-last-page
  @Test func theLastPageIsNeverEmpty() async {
    await forAll(items(), perPage())
      .example( /* items */2 as Int32, /* perPage */ 2 as Int32)
      .example( /* items */0 as Int32, /* perPage */ 2 as Int32)
      .check { items, perPage in
        let pages = pages(items, perPage)
        let beforeTheLast = Int(pages - 1) * Int(perPage)
        #expect(beforeTheLast < Int(items))
      }
  }
  // end snippet
}

let failingOnPurpose = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
