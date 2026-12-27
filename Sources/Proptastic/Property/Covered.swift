extension Property {
  /// Once the tries `tried` says all passed, whether each label `require` asked for came up often
  /// enough (decisions 45 and 107): more tries while that's unsure, doubling up to 64 times those
  /// asked; a failure once a label is surely too rare; and the labels still unsure at the cap,
  /// incomplete, said on the pass and kept in `sources` for its event, or failing it with
  /// `PROPTASTIC_INCOMPLETE=fail`. How far the tries came, or nil where the run failed, which was
  /// said.
  func covered(
    _ sources: inout Sources, _ tried: Count, _ run: Run,
    _ body: @escaping (repeat each Value) throws -> Void
  ) async -> Count? {
    var judge = Judge(
      certainty: run.settings.certainty, exact: sources.every != nil || sources.states != nil)
    let most = sources.limit * Coverage.more
    var count = tried
    var verdict = judge.look(run.labels, tries: count.tried)
    // A budget that ran out stops the tries drawn again as it stopped the first.
    while !verdict.unsure.isEmpty, verdict.tooRare.isEmpty, sources.limit < most, run.tries > 0 {
      sources.limit *= 2
      guard let more = await self.tried(&sources, from: count, run, body) else { return nil }
      count = more
      verdict = judge.look(run.labels, tries: count.tried)
    }
    guard verdict.tooRare.isEmpty else {
      run.tooRare(verdict.tooRare, after: count)
      return nil
    }
    guard verdict.unsure.isEmpty || run.incomplete(verdict.unsure, after: count) else {
      return nil
    }
    sources.incomplete = verdict.unsure
    return count
  }
}

extension Run {
  /// Fails the run for `labels` surely too rare after the tries of `count`, with no counterexample, as no one
  /// input is wrong: a fact for each, the rerun line, what to do, then the `classify` table.
  func tooRare(_ labels: [String], after count: Count) {
    let tries = count.tried
    let rare = Set(labels)
    var facts = self.labels.required.filter { asked in rare.contains(asked.label) }.map { asked in
      let held = self.labels.count(asked.label)
      let told = Coverage.told(asked.label, held: held, tries: tries, asked: asked.percent)
      return Fact(key: "too rare", value: told)
    }
    if let rerun = rerun(from: seed) { facts.append(Fact(key: "rerun", value: rerun)) }
    let header = "\(shown) covered too little in \(grouped(tries)) tries (seed \(seed))"
    let report = block(header, facts: facts, warnings: [Coverage.hint], width: width)
    let message = report + "\n\n" + self.labels.table(tries: tries) + sizesTable
    inconclusive(.coverage, labels, after: count.made, message)
  }

  /// Says `labels`, still unsure at the cap after the tries of `count`, on the pass: what each held, which way
  /// it leans, the rerun line, what settles it and how to fail on it. Or, with
  /// `PROPTASTIC_INCOMPLETE=fail`, fails the property with the same facts and the `classify`
  /// table. Whether the run still passes.
  func incomplete(_ labels: [Unsure], after count: Count) -> Bool {
    let tries = count.tried
    let fails = settings.incompleteFails
    var facts = labels.flatMap { label in label.facts(certainty: settings.certainty) }
    if let rerun = rerun(from: seed) { facts.append(Fact(key: "rerun", value: rerun)) }
    let verdict = fails ? "failed: its coverage is" : "passed, but its coverage is"
    let header = "\(shown) \(verdict) incomplete after \(grouped(tries)) tries (seed \(seed))"
    let warnings = fails ? [Coverage.settle] : [Coverage.settle, Coverage.toFail]
    let report = block(header, facts: facts, warnings: warnings, width: width)
    guard fails else {
      tell(report)
      return true
    }
    let message = report + "\n\n" + self.labels.table(tries: tries) + sizesTable
    inconclusive(.coverage, labels.map(\.label), after: count.made, message)
    return false
  }

  /// What a failure after `tries` says of its labels: a blank line and the `classify` table,
  /// then the `sizes` table; or nothing when no try was labelled, so failure output stays short.
  func failureStatistics(tries: Int) -> String {
    labels.isEmpty ? "" : "\n\n" + labels.table(tries: tries) + sizesTable
  }

  /// A blank line and the `sizes` table, to go under the `classify` table; nothing when no sized
  /// value was drawn.
  var sizesTable: String {
    sizes.isEmpty ? "" : "\n\n" + sizes.table
  }

  /// A pass's statistics, with `PROPTASTIC_STATISTICS` on and labels or sizes to show: the
  /// header, then the `classify` table and the `sizes` table, each if it has rows, on the test's
  /// standard output.
  func passStatistics(_ count: Count) {
    guard settings.statistics, !labels.isEmpty || !sizes.isEmpty else { return }
    let header = Labels.passed(shown, tries: count.tried, discarded: count.discarded)
    let tables = [
      labels.isEmpty ? nil : labels.table(tries: count.tried), sizes.isEmpty ? nil : sizes.table,
    ]
    reporting.tell(([header] + tables.compactMap { $0 }).joined(separator: "\n"))
  }

  /// `text` painted where colour is on.
  func painted(_ text: String) -> String {
    colours ? Colour.painted(text) : text
  }
}
