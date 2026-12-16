// The leap-year rule as a model, a process of its own that speaks proptastic's model protocol: it
// names itself and its outcomes, then answers each year it's given, `[2000]`, with whether it's a
// leap year and which case of the rule it is. With `cases`, the outcomes are the rule's four
// cases, so a run fails unless each came up; without, leap and common.
import Foundation

// snippet: how-sure-cases
/// One of the rule's cases: its name, what it is, and whether it's a
/// leap year.
struct Case {
  let name: String
  let about: String
  let leap: Bool
}

/// The rule's four cases.
let cases = [
  Case(name: "common", about: "not a multiple of 4", leap: false),
  Case(name: "leap", about: "a multiple of 4, not of 100", leap: true),
  Case(name: "century", about: "a multiple of 100, not of 400", leap: false),
  Case(name: "every-400th", about: "a multiple of 400", leap: true),
]

/// Which of the rule's cases `year` is, written as the rule is said.
func decide(_ year: Int) -> Case {
  if year % 400 == 0 {
    cases[3]
  } else if year % 100 == 0 {
    cases[2]
  } else if year % 4 == 0 {
    cases[1]
  } else {
    cases[0]
  }
}
// end snippet

/// Writes `line` to proptastic at once: a pipe's output is otherwise held back.
func say(_ line: String) {
  FileHandle.standardOutput.write(Data((line + "\n").utf8))
}

let byCase = CommandLine.arguments.dropFirst().first == "cases"
let outcomes =
  byCase
  ? cases.map { rule in #"{"name":"\#(rule.name)","about":"\#(rule.about)"}"# }
  : [#"{"name":"leap","about":"a leap year"}"#, #"{"name":"common","about":"not a leap year"}"#]
say(
  #"{"model":"Calendar.isLeap","outcomes":[\#(outcomes.joined(separator: ","))],"version":"1.0.0"}"#
)
while let line = readLine() {
  let inner = line.trimmingCharacters(in: .whitespaces)
  guard let year = Int(inner.dropFirst().dropLast().trimmingCharacters(in: .whitespaces)) else {
    say(#"{"error":"a year, as [2000], not \#(line)"}"#)
    continue
  }
  let rule = decide(year)
  let said = byCase ? rule.name : rule.leap ? "leap" : "common"
  say(#"{"outcome":"\#(said)","answer":\#(rule.leap)}"#)
}
