import Foundation
import ProptasticModels

/// One TLC job that judges some of a property's steps, each once (decision 110): a module,
/// `<Spec>Traced`, that extends the module `FollowedModule` writes, holds the steps as data, and
/// has TLC ask the spec of each whether it allows it (Cirstea, Kuppe, Loillier, Merz and Rosset,
/// "Validating Traces of Distributed Programs Against TLA+ Specifications"). Every spec variable is
/// given, so TLC searches nothing: each step is an initial state, the state before it, and is
/// judged by its one step out. TLC prints only the steps it doesn't find the spec's own, so a big
/// job prints little.
struct TLCTraces {
  let spec: TracedSpec

  /// As long as TLC may take: a job of 200,000 steps took 5 s in the spike.
  static let limit = Duration.seconds(600)

  /// What `tlc` says of each of `judged`, which `steps` holds; or why it couldn't say.
  func judged(by tlc: TLC, _ steps: TracedSteps, _ judged: [TracedSteps.Step])
    throws(ModelFailure) -> [TracedSteps.Step: TracedSteps.Verdict]
  {
    let name = spec.config.name + "Traced"
    do throws(TLCFailure) {
      let module: String
      do throws(NotTLA) {
        module = try self.module(name, steps, judged)
      } catch {
        throw TLCFailure(reason: error.reason)
      }
      let printed = try tlc.run(
        spec.job(name, module), library: spec.config.directory, limit: Self.limit)
      try TracedSpec.finished(printed, otherwise: "it printed no verdict")
      return Self.verdicts(printed, judged)
    } catch {
      throw ModelFailure(
        description: "proptastic: TLC couldn't judge spec \(spec.config.name)'s steps: "
          + error.reason)
    }
  }

  /// Each step's verdict: the spec's own step, unless TLC printed otherwise.
  static func verdicts(_ printed: String, _ judged: [TracedSteps.Step])
    -> [TracedSteps.Step: TracedSteps.Verdict]
  {
    var out: [TracedSteps.Step: TracedSteps.Verdict] = Dictionary(
      uniqueKeysWithValues: judged.map { step in (step, .taken) })
    // What TLC said of a step: `<<"proptastic", 12, "not">>`.
    let said = #/^<<"proptastic", (?<step>\d+), "(?<verdict>unchanged|not)">>$/#
    for match in printed.matches(of: said.anchorsMatchLineEndings()) {
      guard let place = Int(match.output.step), judged.indices.contains(place - 1) else { continue }
      out[judged[place - 1]] = match.output.verdict == "not" ? .notAllowed : .unchanged
    }
    return out
  }

  /// The module: the job's states, lasts and steps as data, numbered from 1 in the order the steps
  /// use them, and the init and next that judge each step.
  func module(_ name: String, _ steps: TracedSteps, _ judged: [TracedSteps.Step]) throws(NotTLA)
    -> String
  {
    var states = Numbered<TLAState>()
    var lasts = Numbered<TLA>()
    var rows: [String] = []
    for step in judged {
      let before = states.of(steps.state(at: step.before))
      let last = step.first ? 0 : lasts.of(steps.last(at: step.last))
      let after = step.first ? 0 : states.of(steps.state(at: step.after))
      rows.append("<<\(before), \(last), \(after)>>")
    }
    var records: [String] = []
    for state in states.items { records.append(try spec.record(state)) }
    var written: [String] = []
    for last in lasts.items { written.append(try last.written(models: spec.config.modelValues)) }
    let header = spec.header(
      name, for: "steps a property's runs took, each judged by spec \(spec.config.name).")
    return header + "TracedStates == <<\n  " + records.joined(separator: ",\n  ")
      + "\n>>\n\nTracedLasts == <<" + written.joined(separator: ", ") + ">>\n\nTracedSteps == <<"
      + rows.joined(separator: ", ") + ">>\n\n" + verdicts + judging + "====\n"
  }

  /// Each step an initial state, the state before it, and the step out of it that judges it.
  private var judging: String {
    let variables = spec.variables
    let initial = variables.map { variable in
      "\(variable) = TracedStates[TracedSteps[traced][1]].\(variable)"
    }
    let unchanged = variables.joined(separator: ", ")
    return """
      TracedInit == /\\ traced \\in DOMAIN TracedSteps
                    /\\ last = <<"Init">>
                    /\\ \(initial.joined(separator: "\n              /\\ "))

      TracedNext == UNCHANGED <<traced, last, \(unchanged)>> /\\ TracedJudged


      """
  }

  /// A step's verdict: the spec's step if the spec reaches the state after by the step's action,
  /// unchanged if it changed nothing where the spec has no such step, else not allowed. A run's
  /// first state is judged by the spec's init. TLC prints each verdict but the spec's step. TLA+
  /// defines an operator before it's used, so these come first.
  private var verdicts: String {
    let primed = spec.variables.map { variable in "\(variable)' = after.\(variable)" }
      .joined(separator: " /\\ ")
    return """
      TracedVerdict(step) ==
        LET after == TracedStates[step[3]]
            done == TracedLasts[step[2]]
        IN IF ENABLED (last' = done /\\ \(primed) /\\ \(spec.next)) THEN "taken"
           ELSE IF TracedStates[step[1]] = after /\\ ~ENABLED (last' = done /\\ \(spec.next))
                THEN "unchanged"
           ELSE "not"

      TracedJudged ==
        LET step == TracedSteps[traced]
            verdict == IF step[2] = 0 THEN IF \(spec.initial) THEN "taken" ELSE "not"
                       ELSE TracedVerdict(step)
        IN verdict = "taken" \\/ PrintT(<<"proptastic", traced, verdict>>)


      """
  }
}

/// Items numbered from 1 in the order first asked for.
private struct Numbered<Item: Hashable> {
  private var ids: [Item: Int] = [:]
  private(set) var items: [Item] = []

  /// The number of `item`, given it the first time it's asked for.
  mutating func of(_ item: Item) -> Int {
    if let known = ids[item] { return known }
    items.append(item)
    ids[item] = items.count
    return items.count
  }
}
