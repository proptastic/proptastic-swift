import Foundation

/// What kind of sized value a size was drawn for (decision 100).
enum SizedKind: Equatable {
  case list, set, map, bytes, string

  /// Its rows' word, `strings in basket`.
  var plural: String {
    switch self {
    case .list: "lists"
    case .set: "sets"
    case .map: "maps"
    case .bytes: "byte strings"
    case .string: "strings"
    }
  }
}

/// One sized value a try drew: the draw it's in, whether it's the draw itself, its kind and its
/// size, a string's in Unicode scalars, as `ofLength` counts them.
struct SizedValue: Equatable {
  var draw: Int
  var itself: Bool
  var kind: SizedKind
  var size: Int
}

/// The sized values a try draws as it draws them: which draw it's in, and how many sized values
/// it's inside, so one inside none is the draw itself.
struct Measured {
  private var draw = 0
  private var open = 0
  /// Each sized value drawn, in the order each was finished.
  private(set) var drawn: [SizedValue] = []

  /// The draw at `place` starts.
  mutating func drawing(_ place: Int) {
    draw = place
    open = 0
  }

  /// A sized value starts: whether it's the draw itself, inside no other.
  mutating func sizing() -> Bool {
    defer { open += 1 }
    return open == 0
  }

  /// The sized value started, the draw `itself` or not, was drawn, of `kind` and `size`.
  mutating func sized(_ itself: Bool, _ kind: SizedKind, _ size: Int) {
    open -= 1
    drawn.append(SizedValue(draw: draw, itself: itself, kind: kind, size: size))
  }
}

/// The 50th, 90th and 99th percentile sizes of a row, by nearest rank.
struct Percentiles: Equatable {
  var p50: Int
  var p90: Int
  var p99: Int
}

/// How big a run's counted tries' sized values came out (decision 100): each sized draw a row
/// named by the draw, `basket`, and each kind of sized value inside one a row, `strings in
/// basket`; rows in the order of the draws, each draw's own first. Printed as the `sizes` table
/// under the `classify` table:
///
/// ```text
///   sizes       p50   p90   p99
///   basket        5    18    34
/// ```
final class Sizes: @unchecked Sendable {
  /// A row's key: its draw, and the kind of value inside it, nil for the draw itself.
  private struct Key: Equatable {
    var draw: Int
    var inside: SizedKind?
  }

  private let lock = NSLock()
  private var counts: [(key: Key, sizes: [Int: Int])] = []
  private var names: [String?] = []

  /// Counts the sized values `drawn` of a try the run counts, its draws named by `names`.
  func add(_ drawn: [SizedValue], names: [String?]) {
    lock.withLock {
      self.names = names
      for value in drawn {
        let key = Key(draw: value.draw, inside: value.itself ? nil : value.kind)
        if let row = counts.firstIndex(where: { counted in counted.key == key }) {
          counts[row].sizes[value.size, default: 0] += 1
        } else {
          counts.append((key, [value.size: 1]))
        }
      }
    }
  }

  /// Whether no sized value was drawn.
  var isEmpty: Bool { lock.withLock { counts.isEmpty } }

  /// Each row's label and percentiles, in the order of the draws, each draw's own first.
  var rows: [(label: String, percentiles: Percentiles)] {
    let (counts, names) = lock.withLock { (self.counts, self.names) }
    let ordered = Set(counts.map(\.key.draw)).sorted().flatMap { draw in
      let drawn = counts.filter { row in row.key.draw == draw }
      return drawn.filter { row in row.key.inside == nil }
        + drawn.filter { row in row.key.inside != nil }
    }
    return ordered.map { row in (label(row.key, names: names), percentiles(row.sizes)) }
  }

  /// The table, each line indented two spaces, as the `classify` table is.
  var table: String {
    let rows = self.rows
    let longest = rows.reduce("sizes".count) { width, row in max(width, row.label.utf16.count) }
    var out = "  " + padded("sizes", to: longest + 4) + "  p50   p90   p99"
    for (label, said) in rows {
      let figures = [said.p50, said.p90, said.p99].map { size in rightAligned(grouped(size), 5) }
      out += "\n  " + padded(label, to: longest + 4) + figures.joined(separator: " ")
    }
    return out
  }

  /// The rows as an event records them, under `sizes`; nil when nothing sized was drawn.
  var recorded: JSON? {
    let rows = self.rows
    guard !rows.isEmpty else { return nil }
    return .object(
      rows.map { row in
        let said = row.percentiles
        return (
          row.label,
          .object([
            ("p50", .number(said.p50)), ("p90", .number(said.p90)), ("p99", .number(said.p99)),
          ])
        )
      })
  }

  /// A row's label: its draw by its name, else `value 2`, or `the value` where there's one draw;
  /// `strings in …` for the values of a kind inside it.
  private func label(_ key: Key, names: [String?]) -> String {
    let named = key.draw < names.count ? names[key.draw] : nil
    let draw = named ?? (names.count <= 1 ? "the value" : "value \(key.draw + 1)")
    return key.inside.map { kind in "\(kind.plural) in \(draw)" } ?? draw
  }
}

/// A row's 50th, 90th and 99th percentiles.
private func percentiles(_ sizes: [Int: Int]) -> Percentiles {
  Percentiles(
    p50: percentile(50, of: sizes), p90: percentile(90, of: sizes), p99: percentile(99, of: sizes))
}

/// The least size at or above which `percent` of the values counted in `sizes` fall, by nearest
/// rank; 0 where none were counted.
func percentile(_ percent: Int, of sizes: [Int: Int]) -> Int {
  let all = sizes.values.reduce(0, +)
  let rank = max((all * percent + 99) / 100, 1)
  var seen = 0
  let counted = sizes.keys.sorted().compactMap { size in sizes[size].map { count in (size, count) }
  }
  for (size, count) in counted {
    seen += count
    if seen >= rank { return size }
  }
  return 0
}
