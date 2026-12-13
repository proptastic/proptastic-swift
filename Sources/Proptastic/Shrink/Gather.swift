/// The choices an item is: from its flag, if it has one, to its last.
struct Item {
  let from: Int
  let length: Int

  func holds(_ at: Int) -> Bool {
    (from..<from + length).contains(at)
  }
}

/// Java's sums are signed, so no choice of a bound past the largest signed one is filled or
/// gathered into.
let largestSummed = UInt64(Int64.max)

/// Gathering and filling: a choice's value spread over the others of its bound, the item that held
/// it deleted, and what's left of a sum moved into the last item it fits.
extension Shrinker {
  /// Empties each choice into the room the others of its bound have, up to their bound, and
  /// deletes the item that holds it: a sum of 5,000 of items up to 1,000 shrinks to five 1,000s,
  /// where lowering or deleting any one item alone drops the sum below and passes. An item drawn
  /// from 1, whose choice is one less than its value, is spread as one more than its choice too.
  func gatherEach() async -> Bool {
    var progress = false
    var from = count
    // From the last choice down to the second: the first has no flag before it.
    while from > 1 {
      from -= 1
      if from < count && bound(from) > 1, let item = item(of: from) {
        progress = await gather(from, item) || progress
      }
    }
    return progress
  }

  /// The choice at `from`, in `item`, spread and the item deleted: its value alone where it has
  /// one, else one more than it.
  private func gather(_ from: Int, _ item: Item) async -> Bool {
    if value(from) > 0, await spread(from, item, extra: 0) { return true }
    return await spread(from, item, extra: 1)
  }

  /// The item the choice at `from` is part of: the innermost element, entry or step that holds it,
  /// as the draws' spans say. Where no span says, as for choices written by hand, the choice and
  /// its flag, the choice of bound 1 before it past any of bound 0; nil if no flag is there.
  private func item(of from: Int) -> Item? {
    let spans = current.spans
    if let span = spans.innermost(from, itemLabels) {
      return Item(from: spans.from(span), length: spans.length(span))
    }
    var flag = from - 1
    while flag > 0 && bound(flag) == 0 {
      flag -= 1
    }
    return bound(flag) == 1 ? Item(from: flag, length: from - flag + 1) : nil
  }

  /// The choice at `from`'s value and `extra` spread over the room the choices of its bound
  /// outside its `item` have, first come first filled, then the item deleted; nothing if they
  /// haven't room for it.
  private func spread(_ from: Int, _ item: Item, extra: UInt64) async -> Bool {
    let bound = bound(from)
    if bound > largestSummed { return false }
    var choices = current.choices
    var left = choices[from].value + extra
    for at in choices.indices where !item.holds(at) && choices[at].bound == bound {
      let moved = min(left, bound - choices[at].value)
      choices[at] = Choice(value: choices[at].value + moved, bound: bound)
      left -= moved
    }
    guard left == 0 else { return false }
    return await attempt(without(choices, at: item.from, count: item.length))
  }

  /// Moves as much of each choice as fits into the next of its bound, the last two first: items
  /// that must reach 1,500 shrink to 500 and 1,000 rather than 700 and 800, as lowering either
  /// alone drops the sum below. Each is one run a round.
  func fillLater() async -> Bool {
    var progress = false
    for from in (0..<count).reversed() {
      progress = await fillNext(from) || progress
    }
    return progress
  }

  /// As much of the choice at `from` as fits moved into the next of its bound.
  private func fillNext(_ from: Int) async -> Bool {
    guard let to = nextOfItsBound(from) else { return false }
    let moved = min(value(from), bound(to) - value(to))
    guard moved > 0 else { return false }
    return await attempt(values: [(from, value(from) - moved), (to, value(to) + moved)])
  }

  /// The next choice of the bound the one at `at` has, a number's and not a flag's; nil past the
  /// end of a best that grew shorter.
  private func nextOfItsBound(_ at: Int) -> Int? {
    guard at < count else { return nil }
    let bound = bound(at)
    guard (2...largestSummed).contains(bound) else { return nil }
    return (at + 1..<count).first { next in self.bound(next) == bound }
  }
}
