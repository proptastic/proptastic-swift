// "Finding a deadlock": the desk's own tests, which pass, then its moves on two threads, which
// find the deadlock, and the fix, which passes and holds the trace TLC found.
import Deadlock
import Proptastic
import ProptasticMacros
import Testing

// snippet: deadlock-tests
@Suite struct TransferDeskTests {
  @Test func aMoveTakesFromOneBookAndGivesToTheOther() {
    let london = Book("London", position: 80, limit: 100)
    let newYork = Book("NewYork", position: 80, limit: 100)
    TransferDesk().move(london, newYork, 15)
    #expect(london.position == 65)
    #expect(newYork.position == 95)
  }

  @Test func aMoveThatWouldPassTheLimitDoesNothing() {
    let london = Book("London", position: 80, limit: 100)
    let newYork = Book("NewYork", position: 90, limit: 100)
    TransferDesk().move(london, newYork, 15)
    #expect(london.position == 80)
    #expect(newYork.position == 90)
  }

  @Test func movesGoBothWays() {
    let london = Book("London", position: 80, limit: 100)
    let newYork = Book("NewYork", position: 80, limit: 100)
    TransferDesk().move(london, newYork, 15)
    TransferDesk().move(newYork, london, 15)
    #expect(london.position == 80)
    #expect(newYork.position == 80)
  }
}
// end snippet

// snippet: deadlock-booking
/// What the desk's callers do to the books: one step, a move.
@StepBuilder
protocol Booking {
  mutating func move(from: String, to: String, quantity: Int)
}
// end snippet

/// The state the threads share: London and New York at 80 of 100, each on a lock proptastic
/// names, and the desk under test.
final class Books<Desk: Transfers>: Sendable, Equatable, CustomStringConvertible {
  let london = Book("London", position: 80, limit: 100, lock: lock("London"))
  let newYork = Book("NewYork", position: 80, limit: 100, lock: lock("NewYork"))
  let desk: Desk

  init(_ desk: Desk) {
    self.desk = desk
  }

  func named(_ name: String) -> Book {
    name == "London" ? london : newYork
  }

  /// Books are alike when their positions are, whichever desk they're on.
  static func == (one: Books, other: Books) -> Bool {
    one.london.position == other.london.position && one.newYork.position == other.newYork.position
  }

  /// `London 80, NewYork 80`.
  var description: String { "London \(london.position), NewYork \(newYork.position)" }
}

// snippet: deadlock-books
extension Books: Booking {
  /// Moves `quantity` between the books named, on the desk.
  func move(from: String, to: String, quantity: Int) {
    // a book's lock isn't reentrant: from a book to itself is no move
    if from != to {
      desk.move(named(from), named(to), quantity)
    }
  }

  /// Whether both books are within their limits: the spec's Within.
  var withinLimits: Bool { fits(london) && fits(newYork) }
}

func fits(_ book: Book) -> Bool {
  book.position <= book.limit
}
// end snippet

// snippet: deadlock-steps
/// Moves between the two books, on whichever desk is given.
func moves<Desk: Transfers>(_ desk: Desk) -> BookingSteps<Books<Desk>> {
  BookingSteps.steps { Books(desk) }
    .move(from: books(), to: books(), quantity: quantities())
    .invariant("no book passes its limit") { books in books.withinLimits }
}

func books() -> some Domain<String> {
  elements("London", "NewYork")
}

func quantities() -> some Domain<Int> {
  integers().atLeast(1).atMost(20)
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct DeadlockTests {
  // snippet: deadlock-threads
  @Test func theInheritedDeskNeverDeadlocks() async {
    await forAll(moves(TransferDesk())).threads(2).check()
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "its page shows what it prints, run by its test"))
struct DeadlockPassesTests {
  // snippet: deadlock-fixed
  @Test func theFixNeverDeadlocks() async {
    await forAll(moves(OrderedTransferDesk())).threads(2).check()
  }
  // end snippet

  // snippet: deadlock-pinned
  @Test func theTraceTLCFoundStaysFixed() async {
    await forAll(moves(OrderedTransferDesk()))
      .threads(2)
      .example(  // the trace TLC found
        thread([BookingStep.move(from: "London", to: "NewYork", quantity: 15)]),
        thread([BookingStep.move(from: "NewYork", to: "London", quantity: 15)]),
      )
      .check()
  }
  // end snippet
}
