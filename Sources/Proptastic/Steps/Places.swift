/// The states runs of steps end at, for `.inEveryState(…)` (decision 223), told apart by what the
/// test's closure gives of each. A state's place is its number in the order they came, from 0. A
/// run plays on one thread at a time, so nothing here is locked.
final class Places {
  private var places: [AnyHashable: Int] = [:]
  private var states: [AnyHashable] = []
  /// What the last run ended at; nil when none has since it was asked for.
  private var last: AnyHashable?
  private var taken: [Said] = []

  /// A run ended at `state`, having taken `taken`.
  func ended(at state: AnyHashable, after taken: [Said]) {
    last = state
    self.taken = taken
  }

  /// Forgets every state.
  func forget() {
    (places, states, last) = ([:], [], nil)
  }

  /// The place of the state the last run ended at, a new one for a state not seen before; nil when
  /// it didn't end, as one whose draw was discarded.
  func place() -> Int? {
    guard let ended = last else { return nil }
    last = nil
    if let known = places[ended] { return known }
    states.append(ended)
    places[ended] = states.count - 1
    return states.count - 1
  }

  /// The state at `place`, as a failure shows it.
  func text(_ place: Int) -> String { shown(states[place].base).flat }

  /// The steps the last run took, as a failure shows them.
  var steps: [String] { taken.map(\.shown.flat) }
}
