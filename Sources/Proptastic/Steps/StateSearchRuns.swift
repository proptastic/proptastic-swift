/// The runs a search over every state asks for, and what it says when it can't go on.
extension StateSearch {
  /// How `state` is first reached, `steps` in: by its way `way`, which took `step`, from the state
  /// `before` it in the order.
  struct First {
    let state: Int
    let before: Int
    let way: Int
    let step: Int
    let steps: Int
  }

  /// A way a run takes, and the step it takes it with, by its place in the graph's tree.
  struct Leg {
    let way: Way
    let step: Int
  }

  /// A run to a state: the choices up to where its steps end, and how many steps those are.
  struct Reaching {
    var choices: [Choice]
    var steps: Int

    /// This run's choices, then one step more, `step`.
    func then(_ step: [Choice]) -> [Choice] { choices + [Choice(value: 1, bound: 1)] + step }

    /// The step a run one step longer took, of all it has `drawn`. A run that `ended` read a last
    /// choice saying no step follows, but at the longest there is; one whose draw was discarded
    /// stopped at the step.
    func took(_ drawn: [Choice], ended: Bool) -> [Choice] {
      Array(drawn.dropLast(ended && steps + 1 < mostSteps ? 1 : 0)[(choices.count + 1)...])
    }
  }

  /// One step more after another run to `state`, `from`, which takes the ways of `path`: the
  /// `way`th there is, `step` its choices so far, to compare with the state's own.
  struct Onward {
    let state: Int
    let path: [Leg]
    let from: Reaching
    var step: [Choice] = []
    var way = 0
  }

  /// A run whose way there is retraced, as it didn't reach the state the ways of `path` led to
  /// before: the first `ways` of them are run to next.
  struct Retracing {
    let path: [Leg]
    var ways = 1
  }

  /// A run, and the step it's to be shown taking: nil where it can't take it.
  struct Differing {
    let from: Reaching
    let step: [Choice]?

    /// The runs that show it: the run, then with the step.
    var runs: [[Choice]] { [from.choices] + (step.map { step in [from.then(step)] } ?? []) }
  }

  /// What a run shown again took, and the place it ended at.
  struct Went {
    let taken: [String]
    let to: Int?
  }

  /// Two runs to `state` that go on from it differently, run again to be shown: what's left to run,
  /// and what ran. Where the first, the state's shortest, may not go on as it's said to, `longer`
  /// is the run that did, and where it led.
  struct Unlike {
    let state: Int
    let one: Differing
    let another: Differing
    let longer: (run: Reaching, to: Int?)?
    var left: [[Choice]]
    var shown: [Went] = []

    init(state: Int, _ one: Differing, _ another: Differing, longer: (Reaching, Int?)? = nil) {
      self.state = state
      self.one = one
      self.another = another
      self.longer = longer
      left = one.runs + another.runs
    }

    /// These two runs, the longer in place of the first, where that, just shown, the last of it
    /// `drawn`, went another way than it's said to.
    func lengthened(_ drawn: [Choice]) -> Unlike? {
      guard let longer, shown.count == 2, let step = one.step else { return nil }
      let asked = one.runs[1].map(\.value)
      let went = shown[0].to == state && shown[1].to == longer.to
      guard !went || drawn.prefix(asked.count).map(\.value) != asked else { return nil }
      return Unlike(state: state, Differing(from: longer.run, step: step), another)
    }
  }

  /// Why it can't say it visited every state.
  struct Stopped: Error, Equatable {
    let header: String
    let facts: [Fact]
    let hint: String

    /// What the property `name` fails with, `width` wide.
    func message(_ name: String, width: Int) -> String {
      block("\(name) failed: \(header)", facts: facts, warnings: [hint], width: width)
    }
  }
}
