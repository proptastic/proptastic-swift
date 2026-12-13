/// What a flaky failure warns, on its `!` lines.
let flakyWarning = """
  flaky: the same input passed and failed, so the result depends on more than the input:
      time, shared state, threads or iteration order. A pinned example will be flaky too.
  """

/// A failure a random try found: its choices, how it failed, its values as the report shows them,
/// and on which try; then whether it passed when it ran again, and whether it was shrunk.
struct Found {
  var choices: [Choice]
  var failure: Failure
  var shown: String
  let tries: Int
  var flaky = false
  var shrunk = false

  /// The failure `failed` of the random try `source` drew, on try `tries`, its values `shown`.
  init(_ failed: Failure, of source: Source, shown: String, on tries: Int) {
    self.init(choices: source.choices.choices, failure: failed, shown: shown, tries: tries)
  }

  init(choices: [Choice], failure: Failure, shown: String, tries: Int, shrunk: Bool = false) {
    self.choices = choices
    self.failure = failure
    self.shown = shown
    self.tries = tries
    self.shrunk = shrunk
  }
}

/// A try that failed, replayed keeping its spans: how it failed, what it drew, and how the report
/// shows its values.
struct Trial {
  let failure: Failure
  let drawn: Typed
  let shown: String
}

extension Property {
  /// `found`, replayed once, then, where the run shrinks, shrunk to the smallest input that fails
  /// the same way (E29). An input that passes when it runs again is flaky and isn't shrunk, as
  /// shrinking would chase noise (decision 18); a shrunk input that doesn't fail the same way when
  /// it runs again is dropped for the one found.
  func shrunk(_ found: Found, _ run: Run, _ body: @escaping (repeat each Value) throws -> Void)
    async -> Found
  {
    guard let start = await trial(found.choices, run, body)?.drawn else {
      var flaky = found
      flaky.flaky = true
      return flaky
    }
    guard run.shrinking else { return found }
    let result = await shrink(start) { candidate in
      guard let tried = await trial(candidate, run, body), tried.failure.same(found.failure)
      else { return nil }
      return tried.drawn
    }
    let smallest = result.choices.choices
    guard let again = await trial(smallest, run, body), again.failure.same(found.failure)
    else { return found }
    return Found(
      choices: smallest, failure: again.failure, shown: again.shown, tries: found.tries,
      shrunk: true)
  }

  /// One try of the check on what `choices` draw, keeping each draw's span: how it failed, what it
  /// drew and how the report shows it, if it failed. A try whose draw was refused or rejected
  /// didn't fail.
  private func trial(
    _ choices: [Choice], _ run: Run, _ body: @escaping (repeat each Value) throws -> Void
  ) async -> Trial? {
    let source = Source.spanned(choices)
    let input = draw(source)
    guard source.refusal == nil, source.rejected == nil,
      case .failed(let failed) = await run.attempt({ try body(repeat each input) })
    else { return nil }
    return Trial(failure: failed, drawn: source.typed, shown: shown(repeat each input))
  }

  /// Records `found` as the property's failure: after how many tries and from which seed, or that
  /// it failed once and then passed.
  func report(_ run: Run, _ found: Found) {
    if found.flaky {
      let header =
        "\(run.name) failed on try \(grouped(found.tries)), then passed when that input ran again"
      run.report(
        found.failure.message, header: "\(header) (seed \(run.seed))", key: "counterexample",
        counterexample: found.shown, warning: flakyWarning)
      return
    }
    let header =
      "\(run.name) failed after \(counted(found.tries, "try", "tries")) (seed \(run.seed))"
    run.report(
      found.failure.message, header: header,
      key: found.shrunk ? "shrunk counterexample" : "counterexample", counterexample: found.shown)
  }
}
