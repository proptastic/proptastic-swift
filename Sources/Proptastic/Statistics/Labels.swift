import Foundation

/// What a run's counted tries marked with `classify` and `require` (decisions 23 and 45): each try
/// the run counts, a corpus entry's or a random one that wasn't discarded, under each label it
/// marked, in the order the property first used them, so two runs compare line for line; and the
/// share `require` asked of each label, in the order asked. Printed under a failure, or on a pass
/// with `PROPTASTIC_STATISTICS` on, never on a pass otherwise, as aligned bars:
///
/// ```text
///   classify    tries
///   empty           6    6.0%  █▎
///   1 to 9         71   71.0%  ██████████████▎
/// ```
final class Labels: @unchecked Sendable {
  private let lock = NSLock()
  private var counts: [(label: String, count: Int)] = []
  private var shares: [(label: String, percent: Double)] = []

  /// What the next try marks, as it runs, carrying the shares asked so far.
  func marking() -> Marks {
    Marks(asked: lock.withLock { shares })
  }

  /// Takes in what a try marked: the shares it asked, kept for the next; and, when the run
  /// `counts` it, each label it held one more, and each it marked but didn't hold listed.
  func marked(_ marks: Marks, counts counted: Bool) {
    let (asked, marked) = (marks.asked, marks.marked)
    lock.withLock {
      shares = asked
      guard counted else { return }
      for (label, held) in marked {
        if let at = counts.firstIndex(where: { kept in kept.label == label }) {
          counts[at].count += held ? 1 : 0
        } else {
          counts.append((label, held ? 1 : 0))
        }
      }
    }
  }

  /// The shares `require` asked, each by its label, in the order asked.
  var required: [(label: String, percent: Double)] { lock.withLock { shares } }

  /// How many counted tries held `label`.
  func count(_ label: String) -> Int {
    lock.withLock { counts.first { kept in kept.label == label }?.count ?? 0 }
  }

  /// Whether no try marked any label.
  var isEmpty: Bool { lock.withLock { counts.isEmpty } }

  /// The counts as an event records them, under `statistics`.
  var recorded: JSON {
    .object(lock.withLock { counts }.map { kept in (kept.label, .number(kept.count)) })
  }

  /// The table, each line indented two spaces, each share of `tries`, at least 1.
  func table(tries: Int) -> String {
    let rows = lock.withLock { counts }
    let of = Double(max(tries, 1))
    let longest = rows.reduce("classify".count) { width, row in max(width, row.label.utf16.count) }
    let column = longest + 4
    var out = "  " + padded("classify", to: column) + "tries"
    for (label, count) in rows {
      let share = 100 * Double(count) / of
      let figures =
        rightAligned(grouped(count), 5) + " " + rightAligned(Shares.onePlace(share), 6) + "%  "
        + bar(share)
      out += "\n  " + padded(label, to: column) + figures.trimmingTrailingSpaces
    }
    return out
  }

  /// `money() passed 100 tries · 4 discarded`: the header a pass's tables go under.
  static func passed(_ property: String, tries: Int, discarded: Int) -> String {
    let discards = discarded == 0 ? "" : " · \(grouped(discarded)) discarded"
    return "\(property) passed \(counted(tries, "try", "tries"))\(discards)"
  }
}

/// The most cells a bar takes, at 100%.
private let cells = 20.0

/// A bar's last cell, in eighths: none, then one to seven.
private let eighths = ["", "▏", "▎", "▍", "▌", "▋", "▊", "▉"]

/// A share as a bar of up to 20 cells, to the nearest eighth of one.
func bar(_ share: Double) -> String {
  let filled = Int((share / 100 * cells * 8 + 0.5).rounded(.down))
  return String(repeating: "█", count: filled / 8) + eighths[filled % 8]
}

/// `text`, then spaces to `column`, at least one, its width counted as Java counts a string's
/// length: in UTF-16 units.
func padded(_ text: String, to column: Int) -> String {
  text + String(repeating: " ", count: max(column - text.utf16.count, 1))
}

/// `text` with spaces before it up to `width` characters.
func rightAligned(_ text: String, _ width: Int) -> String {
  String(repeating: " ", count: max(width - text.count, 0)) + text
}

extension String {
  /// The text without the spaces at its end.
  var trimmingTrailingSpaces: String {
    String(reversed().drop { character in character == " " }.reversed())
  }
}
