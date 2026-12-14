import Foundation
import ProptasticModels

/// The invariants a spec's config names, checked on a state the code reached that the spec doesn't
/// allow, so a failure says which it keeps and which it breaks (decision 34): `keeps   invariants
/// Within, Accounted`, or `breaks  invariant Within: position <= Limit, with position = 110, Limit
/// = 100`. TLC evaluates them, run on a module that extends the spec, its only initial state the
/// code's, with the config's constants and model values as the spec was checked. Only what the
/// config declares is used, so it holds for any spec.
struct Invariants: Sendable {
  let config: SpecConfig
  let names: [String]
  /// TLC, none when `PROPTASTIC_TLC` isn't set.
  let tlc: TLC?
  /// Whether it's a mutant's run, which nobody reads.
  let mutant: Bool

  /// The most a shown definition takes; a longer one shows only the values it names.
  static let shown = 60

  /// How long TLC has to say.
  static let limit = Duration.seconds(60)

  init(_ config: SpecConfig, tlc: TLC?, mutant: Bool) {
    self.config = config
    names = config.invariants
    self.tlc = tlc
    self.mutant = mutant
  }

  /// The lines saying which invariants `state` keeps and breaks, given every variable the spec's
  /// graph has and the step's `last` as TLA+; none when the config names none, or in a mutant's
  /// run.
  func said(_ state: TLAState, variables: [String], last: String) -> [String] {
    guard !names.isEmpty, !mutant else { return [] }
    do throws(NotTLA) {
      return evaluated(try initial(state, variables: variables, last: last), state)
    } catch {
      return unchecked(error.reason)
    }
  }

  /// Each variable TLC's initial state sets, and its value in TLA+: the state's, and the step's
  /// `last` when the spec declares it; or why TLC can't be given the state.
  func initial(_ state: TLAState, variables: [String], last: String) throws(NotTLA) -> [Assigned] {
    let declaresLast = config.variables.contains("last")
    let models = config.modelValues
    var initial: [Assigned] = []
    var missing: [String] = []
    for variable in variables where variable != "last" || declaresLast {
      if let value = state[variable] {
        initial.append(Assigned(name: variable, value: try value.written(models: models)))
      } else if variable == "last" {
        initial.append(Assigned(name: variable, value: last))
      } else {
        missing.append(variable)
      }
    }
    guard missing.isEmpty else {
      throw NotTLA(
        reason: "the steps don't name \(missing.joined(separator: ", ")), which TLC needs")
    }
    return initial
  }

  /// What TLC says of each invariant in the state `initial` writes, or why it couldn't say.
  private func evaluated(_ initial: [Assigned], _ state: TLAState) -> [String] {
    guard let tlc else { return unchecked("set PROPTASTIC_TLC to TLC's tla2tools.jar") }
    let module = config.name + "Holds"
    let job = TLC.Job(
      module: module, modules: [TLC.Written(name: module, text: self.module(module, initial))],
      config: config.constantsConfig + "INIT HoldsInit\nNEXT HoldsNext\n")
    do throws(TLCFailure) {
      let output = try tlc.run(job, library: config.directory, limit: Self.limit)
      return kept(try printed(output), state)
    } catch {
      return unchecked("TLC said " + error.reason)
    }
  }

  /// `  invariants Within, Accounted not checked: <why>`.
  private func unchecked(_ why: String) -> [String] {
    ["  invariants \(names.joined(separator: ", ")) not checked: \(why)"]
  }

  /// `breaks  invariant Within: …` for each broken, then `keeps   invariants …`.
  func kept(_ holds: [String: Bool], _ state: TLAState) -> [String] {
    var out: [String] = []
    var kept: [String] = []
    for invariant in names {
      if holds[invariant] ?? false {
        kept.append(invariant)
      } else {
        out.append("  breaks  invariant \(invariant)\(explained(invariant, state))")
      }
    }
    if !kept.isEmpty {
      out.append(
        "  keeps   \(kept.count == 1 ? "invariant" : "invariants") "
          + kept.joined(separator: ", "))
    }
    return out
  }

  /// `: position <= Limit, with position = 110, Limit = 100`: the invariant's definition, if it's
  /// short, and the value of each variable and constant it names.
  private func explained(_ invariant: String, _ state: TLAState) -> String {
    guard let body = Self.definition(in: config.sources, of: invariant) else { return "" }
    let values = config.values
    var named: [Assigned] = []
    for word in Words.words(Substring(Self.unquoted(body)))
    where !named.contains(where: { known in known.name == word }) {
      if let value = state[word] {
        named.append(Assigned(name: word, value: value.plainly))
      } else if let value = values.first(where: { one in one.name == word }) {
        named.append(value)
      }
    }
    var parts: [String] = body.count <= Self.shown ? [body] : []
    if !named.isEmpty {
      parts.append(
        "with " + named.map { one in "\(one.name) = \(one.value)" }.joined(separator: ", "))
    }
    return parts.isEmpty ? "" : ": " + parts.joined(separator: ", ")
  }

  /// The module: the spec extended, its initial state the code's, printing each invariant.
  func module(_ module: String, _ initial: [Assigned]) -> String {
    let models = config.modelValues
    var out =
      "---- MODULE \(module) ----\n\\* Written by proptastic: spec \(config.name)'s invariants, on "
      + "the state the code reached.\nEXTENDS \(config.name), TLC\n\n"
    if !models.isEmpty { out += "CONSTANTS \(models.joined(separator: ", "))\n\n" }
    out += "HoldsInit ==\n"
    for one in initial { out += "  /\\ \(one.name) = \(one.value)\n" }
    for invariant in names { out += "  /\\ PrintT(<<\"\(invariant)\", \(invariant)>>)\n" }
    let variables = initial.map(\.name).joined(separator: ", ")
    return out + "\nHoldsNext == UNCHANGED <<\(variables)>>\n====\n"
  }

  /// Each invariant's value, as TLC printed it, `<<"Within", TRUE>>`; refused with TLC's error when
  /// one is missing.
  func printed(_ output: String) throws(TLCFailure) -> [String: Bool] {
    var holds: [String: Bool] = [:]
    for line in output.split(separator: "\n")
    where line.hasPrefix("<<\"") && line.hasSuffix(">>") {
      let inside = line.dropFirst(3).dropLast(2)
      guard let split = inside.range(of: "\", ") else { continue }
      switch inside[split.upperBound...] {
      case "TRUE": holds[String(inside[..<split.lowerBound])] = true
      case "FALSE": holds[String(inside[..<split.lowerBound])] = false
      default: continue
      }
    }
    guard names.allSatisfy({ invariant in holds[invariant] != nil }) else {
      throw TLCFailure(reason: TLC.error(output, otherwise: "nothing of them"))
    }
    return holds
  }

  /// `position <= Limit`: the body of `operator ==` in `sources`, on one line, its spaces
  /// collapsed; it goes on over the lines after it that are indented or blank.
  static func definition(in sources: String, of operator: String) -> String? {
    let lines = sources.split(separator: "\n", omittingEmptySubsequences: false)
    for (at, line) in lines.enumerated() where line.hasPrefix(`operator`) {
      let rest = line.dropFirst(`operator`.count).drop(while: \.isWhitespace)
      guard rest.hasPrefix("==") else { continue }
      let more = lines[(at + 1)...].prefix { line in
        line.first.map(\.isWhitespace) ?? true
      }
      let body = ([rest.dropFirst(2)] + more).joined()
      return body.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
    return nil
  }

  /// `text` with each string in double quotes taken out, its escapes inside it.
  static func unquoted(_ text: String) -> String {
    var out = ""
    var quoted = false
    var escaped = false
    for character in text {
      if !quoted {
        if character == "\"" { quoted = true } else { out.append(character) }
      } else if escaped {
        escaped = false
      } else if character == "\\" {
        escaped = true
      } else if character == "\"" {
        quoted = false
      }
    }
    return out
  }
}
