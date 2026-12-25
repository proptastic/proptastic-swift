/// What a check made once a property's tries all ran said: TLC judging the steps the runs of a
/// spec with no graph took (decision 110).
enum Judged {
  /// Every run followed it, or nothing was judged.
  case passed
  /// A run took a step that fails it: from now on, each run is judged as it runs.
  case failed
  /// It couldn't judge them, which was said.
  case refused
}

extension Property {
  /// What `run` follows, judging the runs once they ran, said of them: where it couldn't, said
  /// through the run's reports.
  func judged(_ run: Run) -> Judged {
    do throws(ModelFailure) {
      return try run.following?.failedLater() == true ? .failed : .passed
    } catch {
      run.reporting.say(error.description)
      return .refused
    }
  }

  /// Once the tries `ran`, which `made` counts, all passed, whether what `run` follows passes them too: if a run took a
  /// step that fails it, the examples, the saved counterexample and the tries run again, in order,
  /// judged as they run, and the first to fail fails the property.
  func laterPasses(
    _ ran: [Found], after made: TriesMade, _ run: Run,
    _ body: @escaping (repeat each Value) throws -> Void
  ) async -> Bool {
    switch judged(run) {
    case .passed: return true
    case .refused: return false
    case .failed:
      guard await examplesPass(run, body), await savedPasses(run, body) else { return false }
      await again(ran, after: made, run, body)
      return false
    }
  }

  /// `caught`, a try that failed after the tries `ran`: reported as it failed, unless what `run`
  /// follows, judging the runs once they ran, finds a run that took a step that fails it, when the
  /// tries run again, judged as they run, so a step that fails it is still the failure where it
  /// came first.
  func failed(
    _ caught: Caught, after ran: [Found], _ run: Run,
    _ body: @escaping (repeat each Value) throws -> Void
  ) async {
    switch judged(run) {
    case .passed: await failed(caught, run, body)
    case .refused: return
    case .failed: await again(ran + [caught.found], after: caught.found.before, run, body)
    }
  }

  /// The tries `ran`, run again in order now each is judged as it runs: the first to fail fails
  /// the property. Where none fails now, though one failed what was judged, it's flaky, after the
  /// tries `made` counts.
  func again(
    _ ran: [Found], after made: TriesMade, _ run: Run,
    _ body: @escaping (repeat each Value) throws -> Void
  ) async {
    for found in ran {
      let source = Source.replay(found.choices)
      let input = draw(source)
      let trying = Trying.choices(found.choices)
      let ending = await triedOnce(run, source, trying) { try body(repeat each input) }
      if case .failed(let fault) = ending {
        let caught = Caught(found: found, fault: fault, values: drawn(repeat each input))
        return await failed(caught, run, body)
      }
    }
    run.inconclusive(
      .flaky, [], after: made,
      "\(run.shown): a step its runs took failed once they all ran, but no run fails when run "
        + "again: " + flakyWarning)
  }
}
