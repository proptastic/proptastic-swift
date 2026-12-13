/// Sorting: the items of a list, a map or a stateful test put in order, the simplest first.
extension Shrinker {
  /// Puts the items of each list, map or stateful test in order, the one whose choices are lowest
  /// first: `[300, 100, 200]` to `[100, 200, 300]` in one run, however far each has to move. Where
  /// the order is part of what fails, each two side by side are tried alone instead. So are a
  /// record's fields and a property's draws: two names swap whole.
  func sortItems() async -> Bool {
    var progress = false
    var parent = 0
    while parent < current.spans.count {
      if await sort(parent, itemLabels) {
        progress = true
      } else {
        progress = await sort(parent, [.field]) || progress
      }
      parent += 1
    }
    // A property's draws, which no other span holds.
    return await sort(nil, [.draw]) || progress
  }

  /// Puts the spans of `kinds` straight inside `parent` in order, those outside any span where
  /// it's nil.
  private func sort(_ parent: Int?, _ kinds: [Label]) async -> Bool {
    let items = places(in: current, parent, kinds)
    let sorted = inOrder(current.choices, items)
    guard sorted != items else { return false }
    if await arrange(items, sorted) { return true }
    return await sortPairs(parent, kinds)
  }

  /// Swaps each two spans of `kinds` inside `parent` side by side when the later is lower.
  private func sortPairs(_ parent: Int?, _ kinds: [Label]) async -> Bool {
    var progress = false
    var items = places(in: current, parent, kinds)
    var at = 0
    while at + 1 < items.count {
      if compare(current.choices, items[at], items[at + 1]) == .after {
        var swapped = items
        swapped.swapAt(at, at + 1)
        progress = await arrange(items, swapped) || progress
        // A candidate that drew fewer spans may have left no such parent.
        guard parent.map({ parent in parent < current.spans.count }) ?? true else { break }
        items = places(in: current, parent, kinds)
      }
      at += 1
    }
    return progress
  }

  /// The items drawn straight inside the `parent` span, without their flags.
  func items(in parent: Int) -> [Range<Int>] {
    places(in: current, parent, itemLabels)
  }

  /// The best with `items` in the order `arranged`, what's between them left in place.
  private func arrange(_ items: [Range<Int>], _ arranged: [Range<Int>]) async -> Bool {
    await attempt(rearranged(current.choices, items, arranged))
  }
}

/// `items`, the one whose choices are lowest first. Two alike are the same choices, so which
/// comes first is no matter.
func inOrder(_ choices: [Choice], _ items: [Range<Int>]) -> [Range<Int>] {
  items.sorted { first, second in compare(choices, first, second) == .before }
}

/// Below 0 where the first item is simpler, above where the second is, 0 where they're alike: by
/// their choices' values in turn, a shorter one first where one starts the other.
func compare(_ choices: [Choice], _ first: Range<Int>, _ second: Range<Int>) -> Order {
  inTurn(choices[first].map(\.value), choices[second].map(\.value))
}

/// The spans of `kinds` drawn straight inside the `parent` span, an item without the flag that
/// starts it: a list's first items may have none, where it has a least size, so flags stay where
/// they are.
func places(in best: Typed, _ parent: Int?, _ kinds: [Label]) -> [Range<Int>] {
  let spans = best.spans
  let flag = Choice(value: 1, bound: 1)
  return spans.inside(parent, kinds).map { span in
    let (from, to) = (spans.from(span), spans.to(span))
    let flagged =
      itemLabels.contains(spans.label(span)) && to - from > 1 && best.choices[from] == flag
    return (flagged ? from + 1 : from)..<to
  }
}

/// `choices` with `items` in the order `arranged`, what's between them left in place.
func rearranged(_ choices: [Choice], _ items: [Range<Int>], _ arranged: [Range<Int>]) -> [Choice] {
  var candidate: [Choice] = []
  var past = 0
  for (place, item) in zip(items, arranged) {
    candidate += choices[past..<place.lowerBound]
    candidate += choices[item]
    past = place.upperBound
  }
  return candidate + choices[past...]
}
