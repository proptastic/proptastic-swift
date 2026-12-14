/// How the final states of steps on threads are compared, and shown, when the state's type is
/// `Equatable` (the `stateEquality` binding, E10): by its `==`, which keys the search's cache too,
/// by its hash where it's `Hashable`; shown by its text, or said to have none. A state of any other
/// type isn't compared or cached.
struct Compared<S> {
  let equal: (S, S) -> Bool

  /// How states of type `S` are compared: nil when it isn't `Equatable`.
  init?(_: S.Type) {
    guard let type = S.self as? any Equatable.Type else { return nil }
    equal = equality(type)
  }

  /// `state`'s text, as a failure shows a state that ended otherwise.
  func text(_ state: S) -> String {
    stateText(state) ?? "\(S.self) (no description)"
  }
}

/// Whether two states, each a `T`, are equal by `T`'s `==`.
private func equality<T: Equatable, S>(_: T.Type) -> (S, S) -> Bool {
  { one, other in (one as? T) == (other as? T) }
}

/// What a search has visited: each key with the states seen at it, by their hash where their type
/// is `Hashable`, else by their equality, so a state already searched from isn't searched again
/// (Lowe's cache, 2017); by the key alone where states aren't compared.
struct Visited<Key: Hashable, S> {
  let compared: Compared<S>?
  private var keys: Set<Key> = []
  private var hashed: Set<Pair> = []
  private var listed: [Key: [S]] = [:]

  /// A key and a state's hash key.
  private struct Pair: Hashable {
    let key: Key
    let state: AnyHashable
  }

  init(_ compared: Compared<S>?) {
    self.compared = compared
  }

  /// Visits `state` at `key`: whether it's new there.
  mutating func insert(_ key: Key, _ state: S) -> Bool {
    guard let compared else { return keys.insert(key).inserted }
    if let hashable = state as? any Hashable {
      return hashed.insert(Pair(key: key, state: AnyHashable(hashable))).inserted
    }
    let seen = listed[key, default: []]
    guard !seen.contains(where: { seen in compared.equal(seen, state) }) else { return false }
    listed[key] = seen + [state]
    return true
  }
}
