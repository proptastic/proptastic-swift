import Foundation
import ProptasticModels

/// What a failure TLC traces found says of the step the spec doesn't allow (decision 110), from one
/// more TLC run, made only for the failure that's shown: the states the spec allows from the state
/// before the step, by the step's action, and which of the config's invariants the code's state
/// keeps. It's the same message the graph gives.
struct TracedStep: Sendable {
  let spec: TracedSpec
  let invariants: Invariants
  let tlc: TLC

  /// How long TLC has to say.
  static let limit = Duration.seconds(60)

  /// What TLC said: the states the spec allows, none known when it couldn't say, and the
  /// invariants' lines.
  struct Said: Equatable {
    let allowed: [TLAState]?
    let invariants: [String]
  }

  /// What TLC says of the step `last` from `before` to `did`; with TLC failing, nothing allowed is
  /// known, and the invariants say why.
  func of(_ before: TLAState, _ last: TLA, _ did: TLAState) -> Said {
    do throws(TLCFailure) {
      let printed = try run(before, last, did)
      let kept = names ? invariants.kept(try invariants.printed(printed), did) : []
      return Said(allowed: Self.allowed(printed), invariants: kept)
    } catch {
      return Said(allowed: nil, invariants: ["  TLC said " + error.reason])
    }
  }

  /// `allowed …`, `did …` and `differs …`, from what TLC says of the step `last` from `before` to
  /// `did`, and which invariants the code's state keeps, each on a line of its own.
  func detail(_ before: TLAState, _ last: TLA, _ did: TLAState) -> String {
    let said = of(before, last, did)
    let lines =
      said.allowed.map { allowed in TLA.detail(allowed: allowed, before: [before], did: did) }
      ?? "  did     \(TLA.variables(did))"
    return "\n" + lines + said.invariants.map { line in "\n" + line }.joined()
  }

  /// Whether the invariants are said: the config names some, and it isn't a mutant's run.
  private var names: Bool { !invariants.names.isEmpty && !invariants.mutant }

  /// What TLC printed of the step, or why it couldn't say.
  private func run(_ before: TLAState, _ last: TLA, _ did: TLAState) throws(TLCFailure) -> String {
    let name = spec.config.name + "Step"
    let module: String
    do throws(NotTLA) {
      module = try self.module(name, before, last, did)
    } catch {
      throw TLCFailure(reason: error.reason)
    }
    let printed = try tlc.run(
      spec.job(name, module), library: spec.config.directory, limit: Self.limit)
    try TracedSpec.finished(printed, otherwise: "nothing of the step")
    return printed
  }

  /// Each state TLC printed the spec allows, `<<"proptastic allowed", [x |-> 4]>>`, each once.
  static func allowed(_ printed: String) -> [TLAState] {
    let said = #/^<<"proptastic allowed", (?<state>.*)>>$/#
    var out: [TLAState] = []
    for match in printed.matches(of: said.anchorsMatchLineEndings()) {
      guard case .map(let entries) = try? TLA.read(String(match.output.state)) else { continue }
      // A record's keys are each once: reading it kept the last of a key given twice.
      let state = Dictionary(
        uniqueKeysWithValues: entries.map { entry in (entry.key, entry.value) })
      if !out.contains(state) { out.append(state) }
    }
    return out
  }

  /// The module: two initial states, the one before the step, whose only step out is the step's
  /// action, printing each state it reaches, and the code's, printing each invariant.
  func module(_ name: String, _ before: TLAState, _ last: TLA, _ did: TLAState) throws(NotTLA)
    -> String
  {
    let written = try last.written(models: spec.config.modelValues)
    let printing = names ? invariants.names.map(Self.printing).joined() : ""
    let header = spec.header(
      name,
      for: "what spec \(spec.config.name) allows of a step it doesn't, and the invariants of the "
        + "code's state.")
    return header + "TracedInit ==\n  \\/ /\\ traced = \"before\" /\\ last = <<\"Init\">>\n"
      + (try assigned(before)) + "  \\/ /\\ traced = \"did\" /\\ last = \(written)\n"
      + (try assigned(did)) + printing + next(written)
  }

  /// `     /\ PrintT(<<"Small", Small>>)`: what prints whether the code's state keeps `invariant`.
  private static func printing(_ invariant: String) -> String {
    "     /\\ PrintT(<<\"\(invariant)\", \(invariant)>>)\n"
  }

  /// The step out of the state before: the step's action, `last`, printing each state it reaches.
  private func next(_ last: String) -> String {
    let variables = spec.variables
    let reached = variables.map { variable in "\(variable) |-> \(variable)'" }
      .joined(separator: ", ")
    return """

      TracedNext ==
        \\/ /\\ traced = "before" /\\ traced' = "allowed" /\\ last' = \(last) /\\ \(spec.next)
           /\\ PrintT(<<"proptastic allowed", [\(reached)]>>)
        \\/ /\\ traced # "before" /\\ UNCHANGED <<traced, last, \(variables.joined(separator: ", "))>>
      ====

      """
  }

  /// `     /\ x = 4`, a line for each variable: `state`, every spec variable given.
  private func assigned(_ state: TLAState) throws(NotTLA) -> String {
    var out = ""
    for variable in spec.variables {
      if let value = state[variable] {
        out += "     /\\ \(variable) = \(try value.written(models: spec.config.modelValues))\n"
      }
    }
    return out
  }
}
