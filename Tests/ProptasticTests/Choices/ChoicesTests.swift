import Testing

@testable import Proptastic

@Suite struct ChoicesTests {
  @Test func choicesAreReadWithTheirBounds() throws {
    let choices = try Choices(parsing: "1/1 124/255 0/18446744073709551615 7")
    #expect(choices.text == "1/1 124/255 0/18446744073709551615 7")
    #expect(choices.description == "1/1 124/255 0/18446744073709551615 7/18446744073709551615")
    #expect(
      choices.choices == [
        Choice(value: 1, bound: 1), Choice(value: 124, bound: 255),
        Choice(value: 0, bound: .max), Choice(value: 7, bound: .max),
      ])
  }

  @Test func noChoicesIsTheEmptyText() throws {
    #expect(try Choices(parsing: "").choices.isEmpty)
    #expect(Choices([]).text == "")
  }

  @Test func drawnChoicesAreWrittenWithTheirBounds() {
    let choices = Choices([Choice(value: 2, bound: 4_294_967_295), Choice(value: 0, bound: 1)])
    #expect(choices.text == "2/4294967295 0/1")
    #expect(choices.description == choices.text)
  }

  /// A value past its bound is still a choice: the grammar says only what the text is.
  @Test func aValuePastItsBoundIsRead() throws {
    #expect(try Choices(parsing: "9/3").choices == [Choice(value: 9, bound: 3)])
  }

  @Test(arguments: [" 1/1", "1/1 ", "1/1  0/1", " "])
  func aSpaceTooManyIsSaid(text: String) {
    #expect(
      throws: ChoicesError(
        "`\(text)` has a space too many: choices are one space apart, with none before the first "
          + "or after the last")
    ) { try Choices(parsing: text) }
  }

  @Test(arguments: [
    "01/1", "1/01", "+1/1", "-1/1", "1/", "/1", "1/2/3", "1,000/9", "1e3/9", "x",
    "18446744073709551616/1", "1/18446744073709551616", "\u{FF11}/1", "1\t/1",
  ])
  func anythingElseIsRefused(word: String) {
    #expect(
      throws: ChoicesError("`\(word)` isn't a choice, which is a value and its bound, as `124/255`")
    ) { try Choices(parsing: "0/1 \(word)") }
  }

  @Test(
    arguments: [("0", 0), ("10", 10), ("18446744073709551615", UInt64.max)] as [(String, UInt64)])
  func aNumberIsPlainDigits(digits: String, value: UInt64) {
    #expect(Choices.number(Substring(digits)) == value)
  }
}
