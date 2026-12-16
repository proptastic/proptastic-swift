import Testing

@testable import Proptastic

@Suite struct FaultTests {
  @Test(arguments: [
    ("left: 3\nright: -4.25", "left: #\nright: #"),
    (#"name "al\"ice" and "bob""#, #"name "…" and "…""#),
    ("expected: <Some<7>> but was: <None>", "expected: <#> but was: <#>"),
    ("a < b and c > d", "a <#> d"),
    ("a < b", "a < b"),
    ("x <a<b<c>>> y", "x <a<#>> y"),
    ("an \"open quote", "an \"open quote"),
    ("u64 - 1.x 2. -", "u# - #.x #. -"),
    ("é1", "é#"),
    ("-", "-"),
    ("7-", "#-"),
    ("1,2", "#,#"),
  ])
  func aShapeTakesOutStringsAngledValuesAndNumbers(message: String, shaped: String) {
    #expect(shape(message) == shaped)
  }

  /// An issue recorded saying `message`, at `place`.
  func issue(_ message: String, at place: String?) -> Fault {
    Fault(message: message, kind: .issue(at: place))
  }

  /// An error of the type `type` thrown, saying `message`.
  func thrown(_ message: String, _ type: String) -> Fault {
    Fault(message: message, kind: .thrown(type: type))
  }

  @Test func oneIssuePlaceOrOneShapeIsOneFailure() {
    let here = issue("left: 3", at: "A.swift:1:1")
    #expect(here.same(issue("other words", at: "A.swift:1:1")))
    #expect(here.same(issue("left: 9", at: "B.swift:2:1")))
    #expect(!here.same(issue("other words", at: "B.swift:2:1")))
    #expect(!issue("words", at: nil).same(issue("other words", at: nil)))
    #expect(issue("left: 3", at: nil).same(issue("left: 9", at: nil)))
  }

  @Test func thrownErrorsAreOneFailureOfOneTypeAndShape() {
    #expect(thrown("left: 3", "E").same(thrown("left: 9", "E")))
    #expect(!thrown("left: 3", "E").same(thrown("left: 3", "F")))
    #expect(!thrown("left: 3", "E").same(thrown("other words", "E")))
  }

  @Test func aKeyedFailureIsOneFailureByItsKeyWhateverItSays() {
    let keyed = { (message: String, key: String?) in
      Fault(message: message, kind: .thrown(type: "E"), key: key)
    }
    #expect(keyed("said [1, 2]", "follows model M").same(keyed("said [1]", "follows model M")))
    #expect(!keyed("said [1]", "follows model M").same(keyed("said [1]", "follows model N")))
    #expect(!keyed("said [1]", "follows model M").same(keyed("said [1]", nil)))
    #expect(!keyed("said [1]", nil).same(keyed("said [1]", "follows model M")))
  }

  @Test func aThrownErrorIsNeverTheIssueItSays() {
    #expect(!thrown("left: 3", "E").same(issue("left: 3", at: nil)))
    #expect(!issue("left: 3", at: nil).same(thrown("left: 3", "E")))
  }

  /// A trap at `place`, saying `message`.
  func trap(_ message: String, at place: String) -> Fault {
    Fault(message: message, kind: .trapped(at: place))
  }

  @Test func aTrapIsTheSameAsATrapAtTheSamePlaceOnly() {
    #expect(trap("A.swift:1: Fatal error", at: "A.swift:1").same(trap("other", at: "A.swift:1")))
    #expect(!trap("A.swift:1: Fatal error", at: "A.swift:1").same(trap("same", at: "A.swift:2")))
    #expect(!trap("left: 3", at: "A.swift:1").same(issue("left: 3", at: "A.swift:1")))
    #expect(!trap("left: 3", at: "E").same(thrown("left: 3", "E")))
  }
}
