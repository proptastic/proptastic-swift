/// Lists of values drawn from `elements`, Swift's `Array`, shortest first:
/// `lists(integers(Int32.self))`, `lists(booleans()).ofSize(atMost: 5)`. Each element past the
/// least is a choice of 1 then the element's own, and the list ends with a 0: `[0, 0]` from
/// `integers(Int32.self)` is `1/1 0/4294967295 1/1 0/4294967295 0/1`. So a counterexample shrinks
/// by dropping elements.
public func lists<D: IntoDomain>(_ elements: D) -> Lists<D.AsDomain> {
  Lists(elements: elements.asDomain, sizing: Sizing())
}

/// Lists: made by `lists(…)`.
public struct Lists<D: Domain>: SizedDomain, Refusing {
  let elements: D
  /// Its least and most elements, and its average size.
  public let sizing: Sizing

  var refusal: String? { sizing.refusal ?? Proptastic.refusal(of: elements) }

  /// Its least elements, then one more for each flag that comes up, to its most.
  public func draw(_ source: Source) -> [D.Value] {
    var drawn: [D.Value] = []
    while drawn.count < sizing.least {
      drawn.append(source.draw(elements))
    }
    while drawn.count < sizing.most && source.flag(sizing.more) {
      drawn.append(source.draw(elements))
    }
    return drawn
  }

  /// These lists, sized as `sizing` says.
  public func resized(_ sizing: Sizing) -> Self {
    Lists(elements: elements, sizing: sizing)
  }
}

/// Sets of distinct values drawn from `elements`, Swift's `Set`, smallest first. A value drawn
/// again is dropped; a set that can't reach its least size from the elements discards the try.
public func sets<D: IntoDomain>(_ elements: D) -> Sets<D.AsDomain> where D.Value: Hashable {
  Sets(elements: elements.asDomain, sizing: Sizing())
}

/// Sets: made by `sets(…)`.
public struct Sets<D: Domain>: SizedDomain, Refusing where D.Value: Hashable {
  let elements: D
  /// Its least and most elements, and its average size.
  public let sizing: Sizing

  var refusal: String? { sizing.refusal ?? Proptastic.refusal(of: elements) }

  /// Values until it has its least, then one more for each flag that comes up, to its most.
  public func draw(_ source: Source) -> Set<D.Value> {
    var drawn: Set<D.Value> = []
    var draws = 0
    while drawn.count < sizing.least {
      guard reaches(draws, sizing.least, "sets(…)", source) else { return drawn }
      drawn.insert(source.draw(elements))
      draws += 1
    }
    while drawn.count < sizing.most && source.flag(sizing.more) {
      drawn.insert(source.draw(elements))
    }
    return drawn
  }

  /// These sets, sized as `sizing` says.
  public func resized(_ sizing: Sizing) -> Self {
    Sets(elements: elements, sizing: sizing)
  }
}

/// Maps of distinct keys drawn from `keys`, each to a value from `values`, Swift's `Dictionary`,
/// smallest first. Each entry draws its key, then its value; a key drawn again keeps its first
/// value.
public func maps<K: IntoDomain, V: IntoDomain>(_ keys: K, _ values: V) -> Maps<
  K.AsDomain, V.AsDomain
>
where K.Value: Hashable {
  Maps(keys: keys.asDomain, values: values.asDomain, sizing: Sizing())
}

/// Maps: made by `maps(…)`.
public struct Maps<K: Domain, V: Domain>: SizedDomain, Refusing where K.Value: Hashable {
  let keys: K
  let values: V
  /// Its least and most elements, and its average size.
  public let sizing: Sizing

  var refusal: String? {
    sizing.refusal ?? Proptastic.refusal(of: keys) ?? Proptastic.refusal(of: values)
  }

  /// Entries until it has its least, then one more for each flag that comes up, to its most.
  public func draw(_ source: Source) -> [K.Value: V.Value] {
    var drawn: [K.Value: V.Value] = [:]
    var draws = 0
    while drawn.count < sizing.least {
      guard reaches(draws, sizing.least, "maps(…)", source) else { return drawn }
      entry(source, into: &drawn)
      draws += 1
    }
    while drawn.count < sizing.most && source.flag(sizing.more) {
      entry(source, into: &drawn)
    }
    return drawn
  }

  /// These maps, sized as `sizing` says.
  public func resized(_ sizing: Sizing) -> Self {
    Maps(keys: keys, values: values, sizing: sizing)
  }

  /// One entry, its key then its value, kept unless the key is there already.
  private func entry(_ source: Source, into drawn: inout [K.Value: V.Value]) {
    let key = source.draw(keys)
    let value = source.draw(values)
    if drawn[key] == nil {
      drawn[key] = value
    }
  }
}

/// Whether a collection may draw again for its least, having drawn `draws` values toward
/// `least` distinct ones: once past 10 for each and 100 more (Java's), it rejects the try, `by`
/// the domain that couldn't, and may not.
func reaches(_ draws: Int, _ least: Int, _ by: String, _ source: Source) -> Bool {
  if draws > 10 * least + 100 {
    source.reject(by: by)
    return false
  }
  return true
}

/// `nil` first, then a value from `values`, three tries in four.
public func optionals<D: IntoDomain>(_ values: D) -> Optionals<D.AsDomain> {
  Optionals(values: values.asDomain)
}

/// Optional values: made by `optionals(…)`.
public struct Optionals<D: Domain>: Domain, Refusing {
  let values: D

  var refusal: String? { Proptastic.refusal(of: values) }

  /// A flag, and the value where it's set.
  public func draw(_ source: Source) -> D.Value? {
    source.flag(0.75) ? source.draw(values) : nil
  }
}
