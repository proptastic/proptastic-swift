extension Run {
  /// The search `fuzz` armed for this run's property, ready to search: nil for another property,
  /// one that keeps no files, or a second check of it; nil, having said `NOT-READY`, in a binary
  /// without coverage, whose property then runs its tries as a round. An arming that can't be
  /// read is refused, as a setting is.
  func armed() throws(SettingError) -> Search.Armed? {
    let arming = try Search.Arming.read(launch.environment)
    guard let kept else { return nil }
    let armed = Search.Armed.taken(
      arming, for: kept.line.id, in: tested.id.moduleName, under: settings,
      hangsIn: kept.place.dir)
    return armed?.ready()
  }

  /// This run, saying `ERROR` to `armed`'s answers with the first failure it reports, as one
  /// before the search begins fails a pinned example or the saved counterexample.
  func answering(_ armed: Search.Armed) -> Run {
    var answering = self
    let reporting = self.reporting
    answering.reporting = Reporting { text in
      armed.failedBefore(name, text)
      reporting.say(text)
    }
    return answering
  }
}

extension Property {
  /// Searches in place of the random tries (decision 69), from the inputs the last search of the
  /// property kept and the corpus's entries, until the search ends. A failure is shrunk and saved
  /// as any other, its header counting the tries of a search; else no pass is claimed and no
  /// pass's event written. Either way what it kept goes to the fuzz-only area for the next search.
  func searched(
    _ armed: Search.Armed, _ run: Run, _ kept: Kept,
    _ body: @escaping (repeat each Value) throws -> Void
  ) async {
    let area = FuzzArea(root: kept.place.fuzz, id: kept.line.id)
    var search = Search(armed.plan)
    let (before, entries) = (area.inputs(), kept.entries())
    let seeds = before + entries.map(\.choices)
    let seed = Seed(armed.plan.seed)
    let ended = await search.run(from: seeds) { source, comparing, number in
      let one = Searching(source: source, number: number, seed: seed)
      return await searchedOnce(one, comparing, run, body)
    }
    let searched = FuzzArea.Searched(
      kept: ended.kept, reached: ended.reached, found: ended.failed != nil)
    // An area that can't be written never fails the test: the next search starts afresh.
    try? area.write(searched, cap: armed.keep)
    guard let failed = ended.failed else { return armed.searched(ended.progress) }
    // A search that finds inside its first second has said no `PROGRESS`, and `FOUND` carries no
    // branches, so it says how far it got before it shrinks.
    armed.plan.progress(ended.progress)
    let tries = ended.progress.tries
    let known = entries.held(failed.choices, on: tries, after: before.count)
    var found = Found(
      choices: failed.choices, seed: seed, tries: tries, discarded: 0, fromCorpus: known)
    found.searched = true
    let input = draw(.replay(failed.choices))
    await self.failed(
      Caught(found: found, fault: failed.fault, values: drawn(repeat each input)), run, body)
    armed.found(kept.saved()?.id, tries: tries)
  }

  /// One input of a search, `one`: drawn, then checked with the comparisons armed, written to the
  /// running file first as the search's try, so a crash names it (S10). An input whose draw a
  /// domain refused, as one with no values refuses, is discarded.
  private func searchedOnce(
    _ one: Searching, _ comparing: Search.Comparing, _ run: Run,
    _ body: @escaping (repeat each Value) throws -> Void
  ) async -> Ending {
    let source = one.source
    let input = draw(source)
    if let refusal = source.refusal { return .discarded(by: refusal) }
    return await triedOnce(run, source, one.trying) {
      try comparing.during { try body(repeat each input) }
    }
  }
}

extension [Entry] {
  /// Whether the input a search failed on, `choices` on its try `number`, is one of these, so
  /// `fuzz` says a failure it recorded before isn't new (decision 199): they run right after the
  /// `before` inputs the last search kept, which may hold the same one.
  func held(_ choices: Choices, on number: Int, after before: Int) -> Bool {
    (before + 1..<before + 1 + count).contains(number) || contains { $0.choices == choices }
  }
}

/// One input of a search: where it's drawn from, its number in the search, counting from 1, and
/// the search's seed.
private struct Searching {
  let source: Source
  let number: Int
  let seed: Seed

  /// The try it is, once drawn, as its running file says it.
  var trying: Trying { .searched(seed: seed, number: number, choices: source.choices) }
}
