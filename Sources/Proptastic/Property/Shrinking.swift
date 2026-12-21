/// What a flaky failure warns, on its `!` lines: the report sets its lines after the first four
/// spaces in.
let flakyWarning = """
  flaky: the same input passed and failed, so the result depends on more than the input:
  time, shared state, threads or iteration order. A pinned example will be flaky too.
  """

/// A failure a random try found, as shrinking takes it: the input, the fault, and its drawn values.
struct Caught {
  var found: Found
  var fault: Fault
  var values: [Any]
}

/// A try that failed, replayed keeping its spans: how it failed, what it drew, and its drawn
/// values.
struct Trial {
  let fault: Fault
  let drawn: Typed
  let values: [Any]
}

extension Property {
  /// Reports `caught`, once replayed and, where the run shrinks, shrunk: after how many tries and
  /// from which seed, or that it failed once and then passed; and, where it shrank, the draws that
  /// fail whatever their value, but for a stateful test's.
  func failed(_ caught: Caught, _ run: Run, _ body: @escaping (repeat each Value) throws -> Void)
    async
  {
    let shrunk = await shrunk(caught, run, body)
    let found = shrunk.found
    let header =
      found.flaky
      ? "\(run.shown) failed on try \(grouped(found.tries)), then passed when that input ran again"
      : "\(run.shown) failed after \(counted(found.tries, "try", "tries"))"
        + (found.searched ? " of a search" : "")
    var failure = Failure(
      shrunk.fault, header: "\(header) (seed \(found.seed))",
      input: input(shrunk.values, noting: found.choices))
    failure.shrunk = found.shrunk
    failure.flaky = found.flaky
    failure.statistics = run.failureStatistics(tries: found.tries)
    // Steps name their own failure, so have no such fact (decision 60).
    if found.shrunk && !stateful {
      let explained = Explained(choices: found.choices, seed: found.seed, fault: shrunk.fault)
      failure.free = await failsForAny(
        explained, redraws: run.settings.redraws, run, body)
      failure.input.general = await general(explained, free: failure.free, run, body)
    }
    run.failed(failure, found: found)
  }

  /// `caught`, replayed once, then, where the run shrinks, shrunk to the smallest input that fails
  /// the same way (E29), its draws brought together where that's smaller (decision 193). An input that passes when it runs again is flaky and isn't shrunk, as
  /// shrinking would chase noise (decision 18); a shrunk input that doesn't fail the same way when
  /// it runs again is dropped for the one found.
  func shrunk(_ caught: Caught, _ run: Run, _ body: @escaping (repeat each Value) throws -> Void)
    async -> Caught
  {
    guard let start = await trial(caught.found.choices.choices, run, body)?.drawn else {
      var flaky = caught
      flaky.found.flaky = true
      return flaky
    }
    guard run.settings.shrink else { return caught }
    let result = await shrunkRelated(start, seeing: candidateTest(caught, run, body))
    let smallest = result.choices.choices
    guard let again = await trial(smallest, run, body), again.fault.same(caught.fault)
    else { return caught }
    var found = caught.found
    found.choices = Choices(smallest)
    found.shrunk = true
    found.steps = result.steps
    return Caught(found: found, fault: again.fault, values: again.values)
  }

  /// One try of the check on what `choices` draw, keeping each draw's span: how it failed, what it
  /// drew and its values, if it failed. A try whose draw was refused or rejected didn't fail.
  func trial(
    _ choices: [Choice], _ run: Run, _ body: @escaping (repeat each Value) throws -> Void
  ) async -> Trial? {
    await tried(choices, run, body).trial
  }

  /// One try of the check on what `choices` draw, keeping each draw's span: what it drew, failing
  /// or not, up to any filter that rejected it, and the trial, if it failed.
  func tried(
    _ choices: [Choice], _ run: Run, _ body: @escaping (repeat each Value) throws -> Void
  ) async -> (drew: Typed, trial: Trial?) {
    let source = Source.spanned(choices)
    let input = draw(source)
    guard source.refusal == nil, source.rejected == nil,
      case .failed(let fault) = await run.attempt(
        .choices(source.choices), { try body(repeat each input) })
    else { return (source.drew, nil) }
    return (
      source.typed, Trial(fault: fault, drawn: source.typed, values: drawn(repeat each input))
    )
  }
}
