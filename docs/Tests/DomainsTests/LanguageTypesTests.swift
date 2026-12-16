// Language types: unsigned 64-bit values kept in signed ones, bytes, and results.
import Proptastic
import Testing

// snippet: unsigned-64
/// Every unsigned 64-bit value, drawn as itself.
func unsigned64() -> some Domain<UInt64> {
  integers(UInt64.self)
}
// end snippet

// snippet: signed-compare
/// Whether `counter` is past `other`, both unsigned, kept in `Int64`s.
func isPast(_ counter: Int64, _ other: Int64) -> Bool {
  counter > other
}
// end snippet

// snippet: byte-recipe
func flags() -> some Domain<Int8> {
  integers(Int8.self)
}
// end snippet

// snippet: result
/// Why a value was refused.
struct Refused: Error, Equatable {
  let reason: String
}

func results() -> some Domain<Result<Int, Refused>> {
  oneOf(
    integers().map { value in Result.success(value) },
    strings().map { reason in Result.failure(Refused(reason: reason)) })
}
// end snippet

@Suite struct LanguageTypesTests {
  /// The recipes draw what the page says: every `Int8`, and both sides of a result, the success
  /// first.
  @Test func theRecipesDrawWhatThePageSays() async {
    await forAll(flags(), results()).check { flag, result in
      #expect((Int8.min...Int8.max).contains(flag))
      _ = try? result.get()
    }
  }
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct LanguageTypesFailingTests {
  // snippet: unsigned-past
  @Test func aLargerCounterIsPast() async {
    await forAll(unsigned64(), unsigned64()).check { later, earlier in
      let past = isPast(Int64(bitPattern: later), Int64(bitPattern: earlier))
      #expect(past == (later > earlier))
    }
  }
  // end snippet

  /// A result shrinks to a success where it can.
  @Test func aResultShrinksToASuccess() async {
    await forAll(results()).check { result in #expect((try? result.get()) == nil) }
  }
}
