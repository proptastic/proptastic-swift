/// The most candidates changing a recursive value's shape looks at before it gives up, as a large
/// tree has very many.
private let mostReshaped = 1_500

/// The values a later number is set to, along with a change of shape.
private let smallValues: Range<UInt64> = 0..<7

/// The first simpler failure from `start`, which fails, that a change of shape gives, or `start`,
/// within `budget` runs of `test`: a recursive value's shape changed and its branches kept, tried
/// once nothing else makes progress (decision 207). A balanced tree one level lower, say, takes
/// other branches to stay balanced, and every choice after the height belongs to another draw. So
/// each candidate is replayed by `Branches`.
func reshaped(_ start: Typed, budget: Int, seeing test: ShrinkTest) async -> Shrunk {
  let shrinker = Shrinker(start, budget: budget, seeing: test)
  if let tree = Branches(start) {
    var tried: Set<Branches> = []
    // Each is made only once the ones before it have run.
    for candidate in candidates(tree).prefix(mostReshaped) where tried.insert(candidate).inserted {
      if await shrinker.attempt(candidate) { break }
    }
  }
  return Shrunk(choices: shrinker.current, steps: shrinker.steps, runs: shrinker.runs)
}

/// Each shape alone, then with one number outside the tree set to a small value, as the key a
/// failure deletes has to be one the new tree has.
private func candidates(_ start: Branches) -> some Sequence<Branches> {
  let values = [nil] + smallValues.map(Optional.some)
  return values.lazy.flatMap { value in
    shapes(start).flatMap { shape in
      guard let value else { return [shape] }
      let later = shape.numbers(Branches.top).filter { at in at > 0 }
      return later.map { at in shape.with(Branches.top, at, value) }
    }
  }
}

/// Each number outside the tree one lower, as its height is, then none; each with each change.
private func shapes(_ start: Branches) -> LazySequence<
  FlattenSequence<LazyMapSequence<[Branches], [Branches]>>
> {
  let own = start.parts[Branches.top].own
  let lowered = start.numbers(Branches.top).filter { at in own[at].value > 0 }.map { at in
    start.with(Branches.top, at, own[at].value - 1)
  }
  return (lowered + [start]).lazy.flatMap(changed)
}

/// `shape` as it is, then each branch's flag turned, each branch replaced by one inside it, and
/// each branch's number lowered.
private func changed(_ shape: Branches) -> [Branches] {
  let branches = shape.parts.indices.dropFirst()
  let replaced = branches.flatMap { outer in
    shape.inside(outer).map { inner in shape.replaced(outer, by: inner) }
  }
  return [shape] + branches.flatMap { branch in turned(shape, branch) } + replaced
    + branches.compactMap { branch in lowered(shape, branch) }
}

/// `shape` with the first number of `branch` one lower: a key the failure looks for and the branch
/// that has it go down together, each lowered alone passing.
private func lowered(_ shape: Branches, _ branch: Int) -> Branches? {
  guard let at = shape.numbers(branch).first, shape.parts[branch].own[at].value > 0 else {
    return nil
  }
  return shape.with(branch, at, shape.parts[branch].own[at].value - 1)
}

/// `shape` with the first flag of `branch` turned: raised, it's tried again with the first number
/// of the branch around it one higher, which makes room for what the flag adds.
private func turned(_ shape: Branches, _ branch: Int) -> [Branches] {
  let own = shape.parts[branch].own
  guard let at = own.firstIndex(where: { choice in choice.bound == 1 }) else { return [] }
  let raised = own[at].value == 0
  let turned = shape.with(branch, at, raised ? 1 : 0)
  let outer = shape.outer(branch)
  guard raised, outer != Branches.top, let room = shape.numbers(outer).first else {
    return [turned]
  }
  return [turned, turned.with(outer, room, shape.parts[outer].own[room].value &+ 1)]
}

extension Shrinker {
  /// Whether the tree `candidate` fails, simpler than the best so far: then what it drew is the
  /// best.
  fileprivate func attempt(_ candidate: Branches) async -> Bool {
    if spent { return false }
    runs += 1
    guard case .failed(let drawn) = await test.runBranches(candidate), simpler(drawn, current)
    else { return false }
    current = drawn
    steps += 1
    return true
  }
}
