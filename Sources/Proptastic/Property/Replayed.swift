/// The longest replay token a failure's `replay:` line shows unless `PROPTASTIC_TOKENS` is on; an
/// event has any.
let longestTokenShown = 1_000

extension Run {
  /// The exact id of its property, which its files are named for and a replay token's check is made
  /// of.
  var property: String { Kept.identity(of: tested.id).id }

  /// The line that runs `found` alone, from its `token`, where neither the pin nor the seed brings it
  /// back: it isn't `pinned`, as it has no source form, or it came from what this machine kept, a
  /// search or a token; or on every failure, whatever the token's length, with `PROPTASTIC_TOKENS`.
  func replay(_ token: Token?, of found: Found, pinned: Bool) -> String? {
    guard let token else { return nil }
    let shows =
      settings.tokens
      || (!(pinned && found.seeded) && token.description.utf8.count <= longestTokenShown)
    guard shows else { return nil }
    return Rerun.replay(tested.id, token: token, launch: launch, commands: settings.commands)
  }

  /// Says how a replay of `token`'s input that didn't fail went: that it passed, or what
  /// discarded it, `by`; and that another tz database may have drawn another. Then writes its event,
  /// a pass of that one input, none drawn from its seed.
  func replayed(_ token: Token, discardedBy by: String?) {
    let said =
      by.map { by in "\(shown) discarded the replayed input: \(by)" }
      ?? "\(shown) passed on the replayed input"
    let moved = token.tzdb.flatMap { made in otherTzdbOfToken(made, now: tzdb) }
    tell(block(said, facts: [], warnings: moved.map { line in [line] } ?? [], width: width))
    kept?.write(
      "property-passed",
      [
        ("tries", .number(by == nil ? 1 : 0)), ("discarded", .number(by == nil ? 0 : 1)),
        ("seed", .string(seed.description)), ("corpus", .number(0)),
        ("profile", .string(settings.profile.rawValue)), ("statistics", .object([])),
        ("token", .string(token.description)), ("durationMs", .number(milliseconds)),
      ])
  }

  /// Refuses `token`, which this property didn't draw.
  func misfit(_ token: Token) {
    reporting.say(
      "proptastic: the replay token \(token.shown) doesn't fit \(shown): it's from another test, or "
        + "this one's domains have changed since")
  }
}

/// A replay token's input as it was tried: how that went, what it drew from, and its drawn values.
private struct Replay {
  let ending: Ending
  let source: Source
  let values: [Any]
}

/// A run given a replay token (decision 226): the one input it holds and nothing else, no pinned
/// example, saved counterexample, corpus entry or random try. It fails the property as any
/// counterexample does, but isn't shrunk, or passes, claiming nothing of what a run's tries reach.
/// An input that traps ends the process where it does, as a debugger wants it, and leaves the crash
/// an earlier run kept as it was.
extension Property {
  /// Runs `token`'s input alone, and says how it went; run again where what `run` follows, judging
  /// the runs once they ran, found one took a step that fails it.
  func replayed(
    _ token: Token, _ run: Run, _ body: @escaping (repeat each Value) throws -> Void
  ) async {
    run.kept?.record()
    guard var tried = await replay(token, run, body) else { return }
    switch judged(run) {
    case .passed: break
    case .refused: return
    case .failed:
      guard let judged = await replay(token, run, body) else { return }
      tried = judged
    }
    switch tried.ending {
    case .passed: run.replayed(token, discardedBy: nil)
    case .discarded(let by): run.replayed(token, discardedBy: by)
    case .failed(let fault): failed(tried, fault, token, run)
    }
  }

  /// Reports `fault`, which `token`'s input failed with as `tried`.
  private func failed(_ tried: Replay, _ fault: Fault, _ token: Token, _ run: Run) {
    let choices = tried.source.choices
    let failedOn = "on the replayed input"
    var found = Found(
      choices: choices, seed: run.seed, tries: 0, discarded: 0, fromCorpus: false,
      failedOn: failedOn)
    found.replayed = true
    var failure = Failure(
      fault, header: "\(run.shown) failed \(failedOn)", input: input(tried.values, noting: choices))
    failure.savedUnder = token.tzdb
    run.failed(failure, found: found)
  }

  /// The try `token` replays; nil, having said so, where its choices aren't what this property
  /// draws: before the check runs, but for steps drawn as they're taken, whose choices are only
  /// known once they ran.
  private func replay(
    _ token: Token, _ run: Run, _ body: @escaping (repeat each Value) throws -> Void
  ) async -> Replay? {
    let source = Source.replay(token.choices)
    let input = draw(source)
    guard !run.refused(source) else { return nil }
    let begins = stateful && source.drawn.count < token.count && token.starts(as: source.drawn)
    guard begins || (source.drawn.count == token.count && token.fits(run.property, source.drawn))
    else {
      run.misfit(token)
      return nil
    }
    let trying = Trying.choices(token.choices)
    let ending = await triedOnce(run, source, trying) { try body(repeat each input) }
    guard token.fits(run.property, source.drawn) else {
      run.misfit(token)
      return nil
    }
    return Replay(ending: ending, source: source, values: drawn(repeat each input))
  }
}
