import Foundation
import Synchronization

/// How sure a pass is (decisions 37 and 41): the `how sure:` line under a pass's claim, and, the
/// first time a process prints one, the `why:` line pointing to the docs' guide, word for word as
/// the Java and Rust editions print them. With no failure in `n` independent random draws, the
/// share of inputs drawn the same way that fail is below `1 - 0.05^(1/n)` at 95% confidence, about
/// `3/n`, the rule of three: a bound on the domains' distribution only, so the line says "drawn
/// this way".
enum HowSure {
  /// The docs' guide "How sure is a pass?", which the `why:` line points to.
  static let guide = "https://docs.proptastic.io/concepts/how-sure-is-a-pass/"

  /// Whether this process has pointed to the guide yet: a run is the process the tests run in.
  static let pointed = Pointed()

  /// What a pass counted: a property's tries, a stateful test's runs, or runs of steps on
  /// threads; its raw value is its name in an event's `howSure`.
  enum Unit: String {
    case tries, runs, threadedRuns
  }

  /// The upper bound on the failing share, after `passed` draws with no failure, at 95% confidence.
  static func bound(_ passed: Int) -> Double {
    1 - pow(0.05, 1 / Double(passed))
  }

  /// `  how sure: 0 of 100 tries failed, so under 3% of inputs drawn this way fail it (95%
  /// confidence)`, then the `why:` line the first time `pointed` is asked, each after a line
  /// break, to follow a claim; nothing when no random try ran, as with examples alone.
  static func told(_ passed: Int, of unit: Unit = .tries, pointed: Pointed = pointed) -> String {
    guard passed > 0 else { return "" }
    let counts = unit == .tries ? counted(passed, "try", "tries") : counted(passed, "run", "runs")
    let line =
      "  how sure: 0 of \(counts) failed, so under "
      + "\(under(bound(passed)))% of \(unit == .tries ? "inputs" : "runs") drawn this way fail it "
      + "(95% confidence)"
    return "\n" + line + (pointed.once() ? "\n       why: \(guide)" : "")
  }

  /// What a pass's event says of how sure it is (decision 61): `howSure`, the numbers the `how
  /// sure:` line is worked from, `passed` draws counted in `unit` and the bound unrounded; nothing
  /// when no try was drawn at random, as `told` says nothing then.
  static func said(_ passed: Int, of unit: Unit) -> [(String, JSON)] {
    guard passed > 0 else { return [] }
    let numbers: [(String, JSON)] = [
      ("passed", .number(passed)), ("unit", .string(unit.rawValue)),
      ("bound", .decimal(bound(passed))),
    ]
    return [("howSure", .object(numbers))]
  }

  /// A share as a percentage rounded up to two figures, with no trailing zeros, so `under` it
  /// stays true: 0.0295 is `3`, 0.0950 is `9.6`, as Java's `BigDecimal` rounds it up, from the
  /// share's exact value.
  static func under(_ share: Double) -> String {
    // `2.950000000000000000000000000000e+00`: thirty places past the first digit, far more than a
    // double's own, so a share that isn't two figures exactly has a digit past them.
    let scientific = String(format: "%.30e", share * 100).split(separator: "e")
    let digits = Array(scientific[0].utf8.filter { byte in byte != UInt8(ascii: ".") })
    let kept = digits.prefix(2).reduce(0) { number, digit in number * 10 + Int(digit - 48) }
    let rounded = kept + (digits.dropFirst(2).allSatisfy { digit in digit == 48 } ? 0 : 1)
    let exponent = scientific[1].utf8.dropFirst().reduce(0) { number, digit in
      number * 10 + Int(digit - 48)
    }
    return plain(rounded, (scientific[1].hasPrefix("-") ? -exponent : exponent) - 1)
  }

  /// `kept` times ten to the `power`, written plainly with no trailing zeros: `2.95`, `10`,
  /// `0.002`.
  private static func plain(_ kept: Int, _ power: Int) -> String {
    let places = max(0, -power)
    let digits = String(kept) + String(repeating: "0", count: max(0, power))
    let padded = String(repeating: "0", count: max(0, places + 1 - digits.count)) + digits
    let whole = padded.dropLast(places)
    let fraction = padded.suffix(places).reversed().drop { digit in digit == "0" }.reversed()
    return fraction.isEmpty ? String(whole) : "\(whole).\(String(fraction))"
  }
}

/// Whether the `why:` line has been said: once, whichever thread says it first.
final class Pointed: Sendable {
  private let said = Mutex(false)

  /// Whether this is the first time it's asked.
  func once() -> Bool {
    said.withLock { said in
      defer { said = true }
      return !said
    }
  }
}
