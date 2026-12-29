/// The states runs of steps end at, for `.inEveryState(…)` (decision 223), told apart by what the
/// test's closure gives of each. A state's place is its number in the order they came, from 0. A
/// run plays on one thread at a time, so nothing here is locked.
final class Places {
  /// What the runs have found, which a run that's followed adds to.
  var graph = StateGraph(most: mostValues)
  /// Told of a run's choices as it goes on past those it was given, and the next step's.
  var goingOn: (_ drawn: [Choice], _ next: [Choice]) -> Void = { _, _ in }
  /// After how many runs they walk on.
  var walksAfter = mostValues
  private var places: [AnyHashable: Int] = [:]
  private var states: [AnyHashable] = []
  /// What the last run ended at; nil when none has since it was asked for.
  private var last: AnyHashable?
  private var taken: [TakenStep] = []

  /// A run ended at `state`, having taken `taken`.
  func ended(at state: AnyHashable, after taken: [TakenStep]) {
    last = state
    self.taken = taken
  }

  /// A run that's followed drew a step from `source`, from `from` on, that left it at the state
  /// `state` gives: it may have `source` draw one more.
  func stepped(_ source: Source, from: Int, at state: () -> AnyHashable) {
    let asks = graph.stepped(
      source.drawn, from: from, marked: { Marks.current?.marked.isEmpty == false },
      place: { ends in
        // On its way to where it's sent, the run hasn't ended here, so marks nothing.
        place(of: ends ? state() : Marks.$current.withValue(nil, operation: state))
      })
    guard let asks else { return }
    let step = [Choice(value: 1, bound: 1)] + asks
    source.goOn(step)
    goingOn(source.drawn, step)
  }

  /// Forgets every state, for a search of at most `most` runs.
  func forget(most: Int) {
    (places, states) = ([:], [])
    graph = StateGraph(most: most)
  }

  /// The place of the state the last run ended at, a new one for a state not seen before; nil when
  /// it didn't end, as one whose draw was discarded.
  func place() -> Int? {
    defer { last = nil }
    return last.map(place(of:))
  }

  private func place(of state: AnyHashable) -> Int {
    if let known = places[state] { return known }
    states.append(state)
    places[state] = states.count - 1
    return states.count - 1
  }

  /// The state at `place`, as a failure shows it.
  func text(_ place: Int) -> String { shown(states[place].base).flat }

  /// The steps the last run took, as a failure shows them.
  var steps: [String] { taken.map(\.said.shown.flat) }
}
