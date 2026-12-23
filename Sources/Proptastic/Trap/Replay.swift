import Foundation
import Testing

extension Kept {
  /// Its running file, named for the test and the property's line, so two properties of one test
  /// each have their own.
  var running: URL {
    place.dir.appendingPathComponent(Running.folder)
      .appendingPathComponent(Names.name(line.id + "@" + at) + ".txt")
  }

  /// The try its last run crashed on, when one did: its running file, marked `crashed`. None when
  /// replay is off, as it never replays then.
  func crashed() -> Running? {
    guard settings.replay, let text = (try? Store.read(running)) ?? nil,
      let running = Running(parsing: text), running.crashed
    else { return nil }
    return running
  }

  /// Keeps `trying` as the try that crashed, for the next run to replay in child processes again.
  func keep(crashed trying: Trying) {
    try? Store.replace(running, with: Running(at: at, trying: trying, crashed: true).text)
  }

  /// Forgets the crash: it didn't happen again.
  func forgetCrash() {
    try? Store.delete(running)
  }

  /// A watch on its tries, saying `message` should one trap; none when replay is off.
  func watch(saying message: String) -> Watch? {
    settings.replay ? Watch(file: running, at: at, message: message) : nil
  }
}

extension Run {
  /// What the signal handler says should one of its tries trap (S10): which property crashed, on
  /// which seed, and the line to run it again, before Swift's own crash report.
  var crashLine: String {
    let rerun = Rerun.line(tested.id, seed: seed, launch: launch, commands: settings.commands)
    return "proptastic: \(shown) crashed (seed \(seed)); \(nextRun)\n"
      + (rerun.map { line in "  rerun: \(line)\n" } ?? "")
  }
}

extension Sources {
  /// The source of the try at `index`, counting from 0 and discarded tries among them, as the
  /// run's tries met them: a seed's tries are deterministic.
  mutating func source(at index: Int) -> Source {
    var count = Count()
    var source = next(after: count)
    while count.tried < index {
      count.tried += 1
      source = next(after: count)
    }
    return source
  }
}

extension Property {
  /// In a child process proptastic started to replay a crash: runs the try the file at `path`
  /// names, once, when it's the try of this property, whose `forAll(…)` is at `origin`, and
  /// nothing else. A trap ends the child, which is what its parent looks for.
  func ranAsChild(
    _ path: String, at origin: Origin?, _ run: Run,
    _ body: @escaping (repeat each Value) throws -> Void
  ) async {
    leaveNoCoreDump()
    let text = (try? Store.read(URL(fileURLWithPath: path))) ?? nil
    guard let origin, let running = text.flatMap(Running.init(parsing:)),
      running.at == origin.at
    else { return }
    switch running.trying {
    case .example(let number) where examples.indices.contains(number - 1):
      let example = examples[number - 1]
      _ = await run.attempt { try body(repeat each example) }
    case .choices(let choices), .searched(_, _, let choices):
      let input = draw(.replay(choices))
      _ = await run.attempt { try body(repeat each input) }
    default: return
    }
  }

  /// Replays the try the last run crashed on, where it did, in child processes, and reports it;
  /// then opens the run's running file. Whether the run goes on: it does when no try crashed, or
  /// the one that did doesn't crash again. `environment` is the process's, which says whether it's
  /// a child itself.
  func crashPasses(_ run: inout Run, _ environment: [String: String]) async -> Bool {
    guard let kept = run.kept else { return true }
    if let crashed = kept.crashed(),
      let test = run.tested.test, let children = Children.replaying(test, kept, environment),
      await reportedCrash(crashed.trying, run, children)
    {
      return false
    }
    run.watch = kept.watch(saying: run.crashLine)
    return true
  }

  /// Replays `trying` in `children` and reports it, shrunk where it can be. Whether it was
  /// reported: when it doesn't crash again, its running file goes, and it isn't.
  func reportedCrash(_ trying: Trying, _ run: Run, _ children: Children) async -> Bool {
    switch trying {
    case .example(let number):
      return reportedCrash(example: number, run, children)
    case .random(let seed, let index):
      var sources = Sources(run, seed: seed)
      let found = Found(
        choices: chosen(sources.source(at: index)), seed: seed, tries: index + 1, discarded: 0,
        fromCorpus: false)
      let header = "crashed on try \(grouped(index + 1)) (seed \(seed))"
      return await reportedCrash(found, header, run, children)
    case .searched(let seed, let number, let choices):
      let known = run.kept?.entries().contains { $0.choices == choices } ?? false
      var found = Found(
        choices: choices, seed: seed, tries: number, discarded: 0, fromCorpus: known)
      found.searched = true
      let header = "crashed on try \(grouped(number)) of a search (seed \(seed))"
      return await reportedCrash(found, header, run, children)
    case .choices(let choices):
      let found = Found(
        choices: choices, seed: run.seed, tries: 0, discarded: 0, fromCorpus: false,
        failedOn: "on the input its last run tried")
      return await reportedCrash(found, "crashed on the input its last run tried", run, children)
    }
  }

  /// Replays pinned example `number` in `children`, and reports it where it crashes again: an
  /// example is never shrunk.
  private func reportedCrash(example number: Int, _ run: Run, _ children: Children) -> Bool {
    guard examples.indices.contains(number - 1),
      let fault = children.trapped(.example(number))
    else {
      run.kept?.forgetCrash()
      return false
    }
    let example = examples[number - 1]
    let header =
      "\(run.shown) crashed on example \(number) of \(examples.count), replayed in "
      + counted(children.started, "child process", "child processes")
    let input = Input(values: drawn(repeat each example), names: names)
    run.failed(Failure(message: fault.message, header: header, input: input), example: number)
    return true
  }

  /// Replays `found` in `children`, and where it crashes again shrinks it there, reports it as
  /// `saying`, saves it, and keeps it as the crash the next run replays.
  private func reportedCrash(
    _ found: Found, _ saying: String, _ run: Run, _ children: Children
  ) async -> Bool {
    guard let fault = children.trapped(.choices(found.choices)) else {
      run.kept?.forgetCrash()
      return false
    }
    let caught = await shrunkInChildren(
      Caught(found: found, fault: fault, values: shown(found.choices)), run, children)
    let how = caught.found.shrunk ? "shrunk" : "replayed"
    let header =
      "\(run.shown) \(saying), \(how) in "
      + counted(children.started, "child process", "child processes")
    let failure = Failure(
      message: caught.fault.message, header: header,
      input: input(caught.values, noting: caught.found.choices), shrunk: caught.found.shrunk)
    run.failed(failure, found: caught.found)
    run.kept?.keep(crashed: .choices(caught.found.choices))
    return true
  }

  /// `caught`, a trap, shrunk where the run shrinks, each candidate run in a child of its own and
  /// kept when it traps at the same place (E29). A shrunk input that doesn't trap so when it runs
  /// again is dropped for the one found.
  private func shrunkInChildren(_ caught: Caught, _ run: Run, _ children: Children) async -> Caught
  {
    let start = Source.spanned(caught.found.choices.choices)
    _ = draw(start)
    guard run.settings.shrink else { return caught }
    let result = await shrink(start.typed) { candidate in
      let source = Source.spanned(candidate)
      _ = draw(source)
      guard source.refusal == nil, source.rejected == nil,
        let tried = children.trapped(.choices(source.choices)),
        tried.same(caught.fault)
      else { return nil }
      return source.typed
    }
    let smallest = Choices(result.choices.choices)
    guard let again = children.trapped(.choices(smallest)),
      again.same(caught.fault)
    else { return caught }
    var found = caught.found
    found.choices = smallest
    found.shrunk = true
    found.steps = result.steps
    return Caught(found: found, fault: again, values: shown(smallest))
  }

  /// The choices `source` draws this property's input from, drawn.
  private func chosen(_ source: Source) -> Choices {
    _ = draw(source)
    return source.choices
  }

  /// Each value `choices` draw.
  private func shown(_ choices: Choices) -> [Any] {
    let input = draw(.replay(choices))
    return drawn(repeat each input)
  }
}

extension Kept {
  /// The file a child is told its try in, beside the running file.
  var child: URL { running.deletingPathExtension().appendingPathExtension("child") }
}
