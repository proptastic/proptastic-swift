import Foundation

@testable import Proptastic

/// A model kept in memory, as a process's lines would reach it: it greets with `hello`, then
/// answers each line it's sent as `answering` says, nil being a model that stopped.
final class ScriptedModel: ModelLines, @unchecked Sendable {
  private let lock = NSLock()
  private var waiting: [String]
  private let answering: (String) -> String?
  /// Whether sending is refused, as a pipe to a model that stopped refuses it.
  var refusing = false
  private(set) var sent: [String] = []
  private(set) var closed = false

  init(_ hello: String?, answering: @escaping (String) -> String? = { _ in nil }) {
    waiting = hello.map { line in [line] } ?? []
    self.answering = answering
  }

  func send(_ line: String) throws(ModelFailure) {
    guard !refusing else { throw ModelFailure(description: "Broken pipe") }
    lock.withLock {
      sent.append(line)
      if let answer = answering(line) { waiting.append(answer) }
    }
  }

  func receive() -> String? {
    lock.withLock { waiting.isEmpty ? nil : waiting.removeFirst() }
  }

  func close() -> String? {
    lock.withLock { closed = true }
    return nil
  }
}

/// A model of a year's leap: `leap` for a year divisible by 4, `common` for the rest, which
/// answers whether it's a leap year.
let leapHello = """
  {"model":"LeapYear","outcomes":[{"name":"leap","about":"divisible by 4"},\
  {"name":"common","about":null}],"proved":["leap_iff"],"version":"1.2.0"}
  """

/// `LeapYear`'s answer to a line holding one year.
func leapAnswer(_ line: String) -> String? {
  guard let year = Int(line.dropFirst().dropLast()) else { return #"{"error":"not a year"}"# }
  let leap = year % 4 == 0
  return #"{"outcome":"\#(leap ? "leap" : "common")","answer":\#(leap)}"#
}

/// A model of a counter that counts each increment it's sent, `counted`, which answers the count
/// after each.
let countHello = """
  {"model":"Counter","outcomes":[{"name":"counted","about":null}],"proved":[],\
  "version":"0.1.0"}
  """

/// `Counter`'s answer to a line holding one list of increments: the count after each.
func countAnswer(_ line: String) -> String? {
  let increments = line.dropFirst(2).dropLast(2).split(separator: ",").count
  let counts = (0..<increments).map { index in String(index + 1) }.joined(separator: ",")
  return #"{"outcome":"counted","answer":[\#(counts)]}"#
}

/// The `LeapYear` model, started in memory.
func leapYear() throws(ModelFailure) -> ModelSession {
  try ModelSession(kind: "command", over: ScriptedModel(leapHello, answering: leapAnswer))
}
