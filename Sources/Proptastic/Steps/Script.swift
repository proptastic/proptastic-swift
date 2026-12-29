/// The most steps a try takes.
let mostSteps = 50

/// How likely another step is, each time: a run is 8 steps long on average.
let another = 7.0 / 8.0

/// One step as drawn or pinned: which step, how a failure shows it, and the step itself with its
/// arguments.
struct DrawnStep<S> {
  let kind: Int
  let taking: Taking<S>
  /// The step's name, and its arguments as drawn, which a spec the steps follow compares.
  let name: String
  let arguments: [Any]
  private let writing: () -> Said

  /// The step at `kind`, `said` what a failure shows of it: written each time it's asked for, as
  /// most runs pass and say nothing.
  init(
    kind: Int, said: @autoclosure @escaping () -> Said, taking: Taking<S>, name: String = "",
    arguments: [Any] = []
  ) {
    self.kind = kind
    self.taking = taking
    self.name = name
    self.arguments = arguments
    writing = said
  }

  /// How a failure shows it.
  var said: Said { writing() }

  /// The step written now, where taking it may change what its arguments say.
  var written: DrawnStep {
    let said = said
    return DrawnStep(kind: kind, said: said, taking: taking, name: name, arguments: arguments)
  }

  /// The step taken, having kept `kept`.
  func keeping(_ kept: [KeptHandle]) -> TakenStep { TakenStep(writing: writing, kept: kept) }

  /// Takes it on a state: one that awaits on a thread of proptastic's own, this one waiting.
  var take: (inout S) throws -> Void {
    switch taking {
    case .returns(let take): take
    case .awaits(let awaited): waited(awaited)
    }
  }
}

/// A step a run took, and the handles it kept: how a failure shows it is written once it's asked for.
struct TakenStep {
  let writing: () -> Said
  let kept: [KeptHandle]

  var said: Said { writing().keeping(kept) }
}

/// How a drawn step is taken on a state: by a closure that returns, or one that may suspend.
enum Taking<S> {
  case returns((inout S) throws -> Void)
  case awaits((inout S) async throws -> Void)
}

/// A try's steps, as drawn before any is taken, or as `.example(…)` pins them: what a stateful
/// property's check plays on a new state. Steps that draw from what the run has done are drawn as
/// the try plays them, from the try's own source, lent to its check. A class, so it has no source
/// form of its own: a failure with no trace of its steps pins its seed.
final class Script<S>: CustomStringConvertible {
  let steps: [DrawnStep<S>]
  /// The try's source, when its steps are drawn as the try plays them.
  let lent: Source?
  /// How many steps the play drew from the lent source.
  var played = 0

  init(steps: [DrawnStep<S>]) {
    self.steps = steps
    lent = nil
  }

  /// The steps a try draws from `source` as it plays them.
  init(lent source: Source) {
    steps = []
    lent = source
  }

  /// How many steps were drawn, as a failure with no trace of them shows them: `3 steps`.
  var description: String { counted(steps.count + played, "step", "steps") }
}

/// The steps a try draws: one after another until the flag says stop, or 50 of them, each in a
/// span holding its flag, its pick and its arguments.
struct StepsDomain<S>: Domain {
  let steps: Steps<S>

  func draw(_ source: Source) -> Script<S> {
    let span = source.open(.steps)
    defer { source.close(span) }
    source.startSwarm()
    var drawn: [DrawnStep<S>] = []
    while drawn.count < mostSteps {
      let flag = source.mark
      guard source.flag(another) else { break }
      let step = source.open(.step, from: flag)
      let pick = source.step(of: steps.kinds.count)
      drawn.append(steps.kinds[pick].drawn(from: source, nil))
      source.close(step)
    }
    return Script(steps: drawn)
  }
}

extension Steps {
  /// The run `.example(…)` pins, each step by its name and its arguments.
  func pinned(_ given: [Step]) throws(Refused) -> Script<S> {
    var drawn: [DrawnStep<S>] = []
    for step in given {
      guard let kind = kinds.first(where: { kind in kind.name == step.name }) else {
        throw Refused(reason: "proptastic: there's no step called \(Escaping.quoted(step.name))")
      }
      guard let pinned = kind.pinned(step.arguments) else {
        let gives = step.arguments.map { argument in String(describing: type(of: argument)) }
        throw Refused(
          reason: """
            proptastic: step \(Escaping.quoted(step.name)) takes \(kind.takes), and the example \
            gives (\(gives.joined(separator: ", "))): write each argument as its type, such as \
            1 as Int64
            """)
      }
      drawn.append(pinned)
    }
    return Script(steps: drawn)
  }

  /// The run `.example(…)` pins as records, each a value of the domain `steps(start, domain,
  /// take)` draws them from; refused for steps by name, which `step(…)` pins.
  func pinned(records given: [Any]) throws(Refused) -> Script<S> {
    guard records else {
      let shownGiven = given.map { value in shown(value).flat }.joined(separator: ", ")
      throw Refused(
        reason: """
          proptastic: an example of these steps is step(name, arguments…), such as \
          step("deposit", "alice", 1 as Int64): \(shownGiven)
          """)
    }
    return try pinned(given.map { record in Step(name: kinds[0].name, arguments: [record]) })
  }
}

/// One step for `.example(…)` on a stateful test, by its name and its arguments, each of the type
/// the step takes: `step("deposit", "alice", 1 as Int64)`, as a failure's `pin it:` line writes it.
public func step<each A>(_ name: String, _ arguments: repeat each A) -> Step {
  var parts: [Any] = []
  repeat parts.append(each arguments)
  return Step(name: name, arguments: parts)
}

/// One step pinned by its name, made by `step(…)`.
public struct Step {
  let name: String
  let arguments: [Any]
}
