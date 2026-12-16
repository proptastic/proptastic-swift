import Foundation
import Synchronization

/// How sure a pass is (decisions 37 and 41): the `how sure:` line under a pass's claim, its long
/// form under `PROPTASTIC_EXPLAIN`, and, the first time a process prints one, the `why:` line
/// pointing to the docs' guide, word for word as the Java and Rust editions print them. With no failure in `n` independent random draws, the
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

    /// What one is called: a try, or a run.
    var one: String { self == .tries ? "try" : "run" }

    /// What more than one are called: tries, or runs.
    var many: String { self == .tries ? "tries" : "runs" }

    /// `1 try`, `1,000 runs`.
    func counted(_ count: Int) -> String {
      Proptastic.counted(count, one, many)
    }

    /// What was drawn: inputs, or runs of steps.
    var drawn: String { self == .tries ? "inputs" : "runs" }
  }

  /// The upper bound on the failing share, after `passed` draws with no failure, at 95% confidence.
  static func bound(_ passed: Int) -> Double {
    1 - pow(0.05, 1 / Double(passed))
  }

  /// `  how sure: 0 of 100 tries failed, so under 3% of inputs drawn this way fail it (95%
  /// confidence)`, its long form under it when `explain`, then the `why:` line the first time
  /// `pointed` is asked, each after a line break, to follow a claim; nothing when no random try
  /// ran, as with examples alone.
  static func told(
    _ passed: Int, of unit: Unit = .tries, pointed: Pointed = pointed, explain: Bool = false
  ) -> String {
    guard passed > 0 else { return "" }
    let line =
      "  how sure: 0 of \(unit.counted(passed)) failed, so under "
      + "\(under(bound(passed)))% of \(unit.drawn) drawn this way fail it (95% confidence)"
    let long = explain ? explained(passed, of: unit) : []
    let why = pointed.once() ? ["       why: \(guide)"] : []
    return ([""] + [line] + long + why).joined(separator: "\n")
  }

  /// The long form, `PROPTASTIC_EXPLAIN`'s: what was counted, on threads what was searched, how
  /// the bound is worked out, what "drawn this way" covers and doesn't, and why shrinking has no
  /// part in it, each fact four spaces in and wrapped at 80 columns.
  static func explained(_ passed: Int, of unit: Unit) -> [String] {
    let inputs = unit == .tries
    let schedules = unit == .threadedRuns ? fact("the schedules", searched) : []
    return whatWasCounted(passed, unit) + schedules + theBound(passed, unit)
      + fact("drawn this way", inputs ? drawnInputs : drawnSteps)
      + fact("edge cases", inputs ? inputEdges : stepEdges)
      + fact("shrinking", "only runs after a failure, so it has no part in a pass.")
  }

  /// What the bound counts, and what it leaves out.
  private static func whatWasCounted(_ passed: Int, _ unit: Unit) -> [String] {
    let each =
      switch unit {
      case .tries: ""
      case .runs: " each a whole sequence of steps,"
      case .threadedRuns: " each a sequence of steps for every thread,"
      }
    return fact(
      "the \(unit.many)",
      "\(grouped(passed)), drawn at random,\(each) and none failed. Examples and corpus entries "
        + "were chosen, not drawn, so they aren't counted.")
  }

  /// The bound, worked out: the exact share, and the rule of three it's close to.
  private static func theBound(_ passed: Int, _ unit: Unit) -> [String] {
    let exact = exact(bound(passed))
    let all = passed == 1 ? "the one \(unit.one)" : "all \(unit.counted(passed))"
    // A non-breaking space keeps the formula on one line.
    let formula = "1\u{a0}-\u{a0}0.05^(1/\(passed))"
    let rule = passed < ruleOfThreeFrom ? "" : ", about 3/\(passed): the rule of three"
    return fact(
      "the bound",
      "if \(exact)% of \(unit.drawn) drawn this way failed, \(all) would pass only 5% of the "
        + "time, and less often if more failed. So, at 95% confidence, under \(exact)% fail, "
        + "shown rounded up as \(under(bound(passed)))%. That's \(formula)\(rule).")
  }

  /// The fewest draws from which 3/n is within a tenth of the exact bound.
  private static let ruleOfThreeFrom = 20

  /// The widest a line of the long form is, so it reads in a terminal without wrapping.
  private static let width = 80

  private static let searched =
    "every schedule the first line names was run, in a fixed order, not drawn: that part is a "
    + "search, not a sample, so it needs no bound. The bound is over the runs."

  private static let drawnInputs =
    "from this property's domains, which draw small values and each domain's edges most often. "
    + "The bound says nothing of inputs they never draw, nor of how often real use meets any "
    + "input."

  private static let inputEdges =
    "a value outside the domains, or one they seldom draw, may never have been tried: widen "
    + "them, or add it with .edges(…) or .example(…)."

  private static let drawnSteps =
    "steps and their arguments as this property draws them. The bound says nothing of sequences "
    + "it never draws, nor of how often real use takes any."

  private static let stepEdges =
    "a step or an argument the steps never draw was never tried: the counts on the first line "
    + "say which came up."

  /// `key: text`, four spaces in and wrapped at 80 columns, each line after the first six in: a
  /// word goes to the next line when it and the space before it don't fit.
  static func fact(_ key: String, _ text: String) -> [String] {
    var lines: [String] = []
    var line = "    \(key):"
    for word in text.split(separator: " ") {
      if line.unicodeScalars.count + 1 + word.unicodeScalars.count > width {
        lines.append(line)
        line = "     "
      }
      line += " " + word.replacingOccurrences(of: "\u{a0}", with: " ")
    }
    return lines + [line]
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

  /// A share as a percentage to three figures, rounded half up from the share's exact value, with
  /// no trailing zeros: 0.029513 is `2.95`, 0.1 is `10`, as Java's `BigDecimal` rounds it.
  static func exact(_ share: Double) -> String {
    let (digits, power) = scientific(share)
    let kept = digits.prefix(3).reduce(0) { number, digit in number * 10 + digit }
    let rounded = kept + (digits[3] >= 5 ? 1 : 0)
    return plain(rounded, power - 2)
  }

  /// A share as a percentage rounded up to two figures, with no trailing zeros, so `under` it
  /// stays true: 0.0295 is `3`, 0.0950 is `9.6`, as Java's `BigDecimal` rounds it up, from the
  /// share's exact value.
  static func under(_ share: Double) -> String {
    let (digits, power) = scientific(share)
    let kept = digits.prefix(2).reduce(0) { number, digit in number * 10 + digit }
    let rounded = kept + (digits.dropFirst(2).allSatisfy { digit in digit == 0 } ? 0 : 1)
    return plain(rounded, power - 1)
  }

  /// A share as a percentage in scientific form, `2.950000000000000000000000000000e+00`: its
  /// digits, thirty places past the first, far more than a double's own, so a share that isn't
  /// three figures exactly has a digit past them; and the power of ten of the first.
  private static func scientific(_ share: Double) -> (digits: [Int], power: Int) {
    let parts = String(format: "%.30e", share * 100).split(separator: "e")
    let digits = parts[0].utf8.filter { byte in byte != UInt8(ascii: ".") }.map { byte in
      Int(byte) - 48
    }
    let exponent = parts[1].utf8.dropFirst().reduce(0) { number, digit in
      number * 10 + Int(digit) - 48
    }
    return (digits, parts[1].hasPrefix("-") ? -exponent : exponent)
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
