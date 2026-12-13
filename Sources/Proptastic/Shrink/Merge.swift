/// Deletions that take something else with them: an element's value with the flag that starts the
/// next element, and an item with one off the size picked for its list.
extension Shrinker {
  /// Deletes each element's value with the flag that starts the element after it, so the next
  /// element's value takes its place: a long name then `.gIt` becomes `.gIt` alone where neither
  /// element's deletion alone fails. The flag is the next element's first choice.
  func mergeElements() async -> Bool {
    var progress = false
    var span = 0
    while span < current.spans.count {
      let spans = current.spans
      let (from, to) = (spans.from(span), spans.to(span))
      // An element another starts right after: its flag is there, so before the end.
      let merges = spans.label(span) == .element && startsElement(to)
      // The spans are the candidate's once one merges: the one at this place is the next to try.
      if merges, await merge(from, to) {
        progress = true
      } else {
        span += 1
      }
    }
    return progress
  }

  /// Lowers a size picked just before its list by one, with one of the list's items deleted:
  /// under a `flatMap` that sizes a list, a lower size alone drops the last item, which may be the
  /// one that fails, and deleting an item alone leaves the list short.
  /// Each span's items in turn, the same item tried again once one goes, as a candidate past the
  /// budget is refused as one tried before is.
  func lowerSizes() async -> Bool {
    var progress = false
    var (parent, item) = (0, 0)
    while parent < current.spans.count {
      guard let lowered = lowerSize(parent, without: item) else {
        (parent, item) = (parent + 1, 0)
        continue
      }
      if await attempt(lowered) {
        progress = true
      } else {
        item += 1
      }
    }
    return progress
  }

  /// The best with `parent`'s size, the choice just before it, one lower and its `item` deleted;
  /// nil once every item has been tried, where no size can go lower, or where there's none.
  private func lowerSize(_ parent: Int, without item: Int) -> [Choice]? {
    let size = current.spans.from(parent) - 1
    let places = items(in: parent)
    guard size >= 0, item < places.count else { return nil }
    let place = places[item]
    var lowered = without(current.choices, at: place.lowerBound, count: place.count)
    guard lowered[size].value > 0 else { return nil }
    lowered[size] = Choice(value: lowered[size].value - 1, bound: lowered[size].bound)
    return lowered
  }

  /// Deletes the element at `from`, up to `to`, where the next element's flag is, its value with
  /// that flag: after the element's own flag, as a list's elements each have one, or from its
  /// start, as an element drawn with none does.
  private func merge(_ from: Int, _ to: Int) async -> Bool {
    if await attempt(without(current.choices, at: from + 1, count: to - from)) { return true }
    return await attempt(without(current.choices, at: from, count: to + 1 - from))
  }

  /// Whether an element's span starts at `at`, after the one that ends there.
  private func startsElement(_ at: Int) -> Bool {
    guard let next = current.spans.innermost(at, [.element]) else { return false }
    return current.spans.from(next) == at
  }
}
