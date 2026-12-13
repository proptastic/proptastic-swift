extension Search {
  /// A kept input changed into the next one a search runs, as the Java edition's `Mutations`
  /// changes one (decision 69): one to four changes, each a choice changed as `target` changes
  /// one, a span of up to 8 deleted or duplicated, the input spliced with another kept one, or a
  /// span copied from one. Each gives choices any domain can replay, as a replay clamps a choice
  /// to its bound and reads 0 past the end.
  enum Changes {
    /// `from` with one to four changes, taking from one of `others` when a change splices or
    /// copies.
    static func mutated(_ from: Input, among others: [Input], _ random: inout Splittable) -> Input {
      var next = from
      for _ in 0...random.below(4) {
        let other = others.isEmpty ? from : others[random.place(below: others.count)]
        next = once(next, other, &random)
      }
      return next
    }

    /// One change of `from`; `other` itself when `from` has no choices.
    static func once(_ from: Input, _ other: Input, _ random: inout Splittable) -> Input {
      guard !from.isEmpty else { return other }
      switch random.below(5) {
      case 0: return deleted(from, &random)
      case 1: return duplicated(from, &random)
      case 2: return spliced(from, other, &random)
      case 3: return copied(from, other, &random)
      default: return changedOne(from, &random)
      }
    }

    /// One choice changed within its bound.
    static func changedOne(_ from: Input, _ random: inout Splittable) -> Input {
      let index = random.place(below: from.count)
      let choice = from.choices[index]
      return from.with(index, value: Changed.value(&random, choice.value, bound: choice.bound))
    }

    /// A span of up to 8 within `from`: where it starts, and how long it is.
    private static func span(_ from: Input, _ random: inout Splittable) -> Range<Int> {
      let length = min(from.count, random.oneToEight())
      let start = random.place(below: from.count - length + 1)
      return start..<(start + length)
    }

    /// A span of up to 8 left out.
    static func deleted(_ from: Input, _ random: inout Splittable) -> Input {
      let span = span(from, &random)
      return Input.joined([from.slice(0, span.lowerBound), from.slice(span.upperBound, from.count)])
    }

    /// A span of up to 8 written twice.
    static func duplicated(_ from: Input, _ random: inout Splittable) -> Input {
      let span = span(from, &random)
      return Input.joined([
        from.slice(0, span.upperBound), from.slice(span.lowerBound, span.upperBound),
        from.slice(span.upperBound, from.count),
      ])
    }

    /// This input up to a point, then `other`'s from there.
    static func spliced(_ from: Input, _ other: Input, _ random: inout Splittable) -> Input {
      let cut = random.place(below: from.count + 1)
      return Input.joined([from.slice(0, cut), other.slice(min(cut, other.count), other.count)])
    }

    /// A span of `other`'s written over this one's at the same place.
    static func copied(_ from: Input, _ other: Input, _ random: inout Splittable) -> Input {
      guard !other.isEmpty else { return from }
      let place = random.place(below: other.count)
      let length = min(other.count - place, random.oneToEight())
      // A place past this input's end copies nothing.
      let (start, end) = (min(place, from.count), min(place + length, from.count))
      return Input.joined([
        from.slice(0, start), other.slice(start, end), from.slice(end, from.count),
      ])
    }
  }
}
