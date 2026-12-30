import Foundation
import Testing

@testable import Proptastic

/// The contract's golden entries the stores' and domains' own tests don't already read: the
/// choices a reader refuses and what the golden ids' choices draw (the `goldenIds` binding, E23),
/// the calendar's anchor and window, the whole-number scalars' simplest values and edges, and how
/// a `Double` and a `Float` print.
@Suite struct GoldenContractTests {
  let contract: [String: Any]

  init() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    let url = root.appendingPathComponent("contract/v1.json")
    let json = try JSON.read(Data(contentsOf: url))
    contract = try #require(json as? [String: Any])
  }

  /// The value at `path` in the contract, a key at each step.
  func at(_ path: String...) throws -> Any {
    var at: Any = contract
    for key in path {
      at = try #require((at as? [String: Any])?[key], "\(path)")
    }
    return at
  }

  @Test func everyRefusedChoicesTextIsRefusedByTheReader() throws {
    let refused = try #require(try at("counterexamples", "choices", "refused") as? [String])
    #expect(!refused.isEmpty)
    for text in refused {
      #expect(throws: (any Error).self, "\(text)") { try Choices(parsing: text) }
    }
  }

  /// Each golden replay token is the one its input is written as, and is read as those choices; and
  /// each refused one isn't read (decision 226).
  @Test func theGoldenTokensAreWrittenAndReadAndTheRefusedArent() throws {
    let golden = try #require(try at("counterexamples", "tokens", "golden") as? [[String: String]])
    #expect(golden.count >= 7)
    for entry in golden {
      let property = try #require(entry["property"], "\(entry)")
      let choices = try Choices(parsing: try #require(entry["choices"], "\(entry)"))
      let text = try #require(entry["token"], "\(entry)")
      let token = try #require(Token(of: property, choices, tzdb: entry["tzdb"]))
      #expect(token.description == text)
      let read = try #require(Token(parsing: text), "\(entry)")
      #expect(read == token)
      #expect(read.fits(property, choices.choices))
    }
    let refused = try #require(try at("counterexamples", "tokens", "refused") as? [String])
    #expect(!refused.isEmpty)
    for text in refused {
      #expect(Token(parsing: text) == nil, "\(text)")
    }
  }

  /// The golden ids' choices draw what each golden says, through Swift's own domains.
  @Test func theGoldenChoicesDrawWhatTheySay() throws {
    let golden = try #require(try at("counterexamples", "ids", "golden") as? [[String: String]])
    let replayed = { (property: String) in
      let found = try #require(golden.first { entry in entry["property"] == property })
      return Source.replay(try Choices(parsing: try #require(found["choices"])))
    }
    let negatives = try replayed("com.example.MathTest#subtractionUndoesAddition()")
    #expect(negatives.draw(integers(Int32.self)) == -1)
    #expect(negatives.draw(integers(Int32.self)) == .min)
    let name = try replayed("com.example.NameTest#namesRoundTrip()")
    #expect(name.draw(strings()) == "\u{e9}\n\"\u{1f600}")
    let sorted = try replayed("com.example.SortTest#sortKeepsSize()")
    #expect(sorted.draw(lists(integers(Int32.self))) == [0, 0])
  }

  @Test func theCalendarsAnchorAndWindowAreTheContracts() throws {
    #expect(try at("calendar", "anchor") as? String == anchorDay.description)
    #expect(try at("calendar", "window", "atLeast") as? String == earliestDay.description)
    #expect(try at("calendar", "window", "atMost") as? String == latestDay.description)
    let days = try #require(try at("calendar", "window", "days") as? Int64)
    #expect(days == latestDay.number - earliestDay.number + 1)
    #expect(try at("calendar", "edgeShare") as? Double == calendarEdgeShare)
  }

  /// Each fixed-width whole-number scalar the Swift edition draws: its simplest value, drawn from
  /// no choices, and its edges in the contract's order, its ends and then the widths between them.
  @Test func theWholeNumberScalarsAreTheContracts() throws {
    let rows = try #require(try at("scalars", "rows") as? [[String: Any]])
    let byType = Dictionary(
      uniqueKeysWithValues: rows.compactMap { row in
        ((row["swift"] as? [String: Any])?["type"] as? String).map { type in (type, row) }
      })
    let drawn: [String: [String]] = [
      "Int8": scalar(Int8.self), "Int16": scalar(Int16.self), "Int32": scalar(Int32.self),
      "Int64": scalar(Int64.self), "Int128": scalar(Int128.self), "UInt8": scalar(UInt8.self),
      "UInt16": scalar(UInt16.self), "UInt32": scalar(UInt32.self),
      "UInt64": scalar(UInt64.self), "UInt128": scalar(UInt128.self),
    ]
    for (type, simplestAndEdges) in drawn {
      let row = try #require(byType[type], "\(type)")
      let simplest = try #require(row["simplest"] as? String, "\(type)")
      let edges = try #require(row["edges"] as? [String], "\(type)")
      #expect([simplest] + edges == simplestAndEdges, "\(type)")
    }
  }

  /// Each golden of `scalars.printed`, a `Double` or `Float` by its bits, prints as the contract
  /// says, in the counterexample (decision 195).
  @Test func everyPrintedScalarIsTheContracts() throws {
    let golden = try #require(try at("scalars", "printed", "golden") as? [[String: String]])
    #expect(golden.count >= 43)
    for entry in golden {
      let hex = try #require(entry["bits"]?.dropFirst(2), "\(entry)")
      let bits = try #require(UInt64(hex, radix: 16), "\(entry)")
      let value: Any =
        switch entry["scalar"] {
        case "f64": Double(bitPattern: bits)
        default: Float(bitPattern: try #require(UInt32(exactly: bits), "\(entry)"))
        }
      #expect(shown(value).flat == entry["text"], "\(entry)")
    }
  }
}

/// What `type` draws from no choices, then its edges: its least where that isn't 0, its most, and
/// each width edge strictly between them.
private func scalar<T: FixedWidthInteger>(_ type: T.Type) -> [String] {
  let simplest = Source.replay(Choices([])).draw(integers(type))
  let ends = T.min == 0 ? [T.max] : [T.min, T.max]
  let widths = widthEdges.compactMap(T.init(exactly:)).filter { width in !ends.contains(width) }
  return ["\(simplest)"] + (ends + widths).map { value in "\(value)" }
}
