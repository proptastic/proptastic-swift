/// Lists of values drawn from `elements`, Swift's `Array`, shortest first:
/// `lists(integers(Int32.self))`, `lists(booleans()).ofSize(atMost: 5)`. Each element past the
/// least is a choice of 1 then the element's own, and the list ends with a 0: `[0, 0]` from
/// `integers(Int32.self)` is `1/1 0/4294967295 1/1 0/4294967295 0/1`. So a counterexample shrinks
/// by dropping elements.
///
/// ```swift
/// await forAll(lists(integers(Int.self))).check { xs in
///   #expect(xs.sorted().sorted() == xs.sorted())
/// }
/// ```
public func lists<D: IntoDomain>(_ elements: D) -> Lists<D.AsDomain> {
  Lists(elements: elements.asDomain, sizing: Sizing())
}

/// Lists: made by `lists(…)`.
public struct Lists<D: Domain>: SizedDomain, Refusing {
  let elements: D
  /// Its least and most elements, and its average size.
  public let sizing: Sizing

  var refusal: String? { sizing.refusal ?? Proptastic.refusal(of: elements) }

  /// In a list's span, its least elements, then one more for each flag that comes up, to its
  /// most: each element in its own span, from its flag where it has one.
  public func draw(_ source: Source) -> [D.Value] {
    let list = source.open(.list)
    let itself = source.measured.sizing()
    var drawn: [D.Value] = []
    defer {
      source.measured.sized(itself, .list, drawn.count)
      source.close(list)
    }
    while drawn.count < sizing.least {
      drawn.append(source.draw(elements, in: .element))
    }
    while drawn.count < sizing.most {
      let flag = source.mark
      guard source.flag(sizing.more) else { break }
      drawn.append(source.draw(elements, in: .element, from: flag))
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
///
/// ```swift
/// await forAll(sets(integers(Int.self))).check { numbers in
///   #expect(Set(Array(numbers)) == numbers)
/// }
/// ```
public func sets<D: IntoDomain>(_ elements: D) -> Sets<D.AsDomain> where D.Value: Hashable {
  Sets(elements: elements.asDomain, sizing: Sizing())
}

/// Sets: made by `sets(…)`.
public struct Sets<D: Domain>: SizedDomain, Refusing where D.Value: Hashable {
  let elements: D
  /// Its least and most elements, and its average size.
  public let sizing: Sizing

  var refusal: String? { sizing.refusal ?? Proptastic.refusal(of: elements) }

  /// In a set's span, values until it has its least, then one more for each flag that comes up,
  /// to its most: each in an element's span, from its flag where it has one.
  public func draw(_ source: Source) -> Set<D.Value> {
    let set = source.open(.set)
    let itself = source.measured.sizing()
    var drawn: Set<D.Value> = []
    defer {
      source.measured.sized(itself, .set, drawn.count)
      source.close(set)
    }
    var draws = 0
    while drawn.count < sizing.least {
      guard reaches(draws, sizing.least, "sets(…)", source) else { return drawn }
      drawn.insert(source.draw(elements, in: .element))
      draws += 1
    }
    while drawn.count < sizing.most {
      let flag = source.mark
      guard source.flag(sizing.more) else { break }
      drawn.insert(source.draw(elements, in: .element, from: flag))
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
///
/// ```swift
/// await forAll(maps(strings(), integers(Int.self))).check { balances in
///   let entries = balances.map { name, balance in (name, balance) }
///   #expect(Dictionary(uniqueKeysWithValues: entries) == balances)
/// }
/// ```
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

  /// In a map's span, entries until it has its least, then one more for each flag that comes up,
  /// to its most: each in an entry's span, from its flag where it has one.
  public func draw(_ source: Source) -> [K.Value: V.Value] {
    let map = source.open(.map)
    let itself = source.measured.sizing()
    var drawn: [K.Value: V.Value] = [:]
    defer {
      source.measured.sized(itself, .map, drawn.count)
      source.close(map)
    }
    var draws = 0
    while drawn.count < sizing.least {
      guard reaches(draws, sizing.least, "maps(…)", source) else { return drawn }
      entry(source, from: source.mark, into: &drawn)
      draws += 1
    }
    while drawn.count < sizing.most {
      let flag = source.mark
      guard source.flag(sizing.more) else { break }
      entry(source, from: flag, into: &drawn)
    }
    return drawn
  }

  /// These maps, sized as `sizing` says.
  public func resized(_ sizing: Sizing) -> Self {
    Maps(keys: keys, values: values, sizing: sizing)
  }

  /// One entry, in its span from `from`: its key then its value, kept unless the key is there
  /// already.
  private func entry(_ source: Source, from: Int, into drawn: inout [K.Value: V.Value]) {
    let entry = source.open(.entry, from: from)
    defer { source.close(entry) }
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
///
/// ```swift
/// await forAll(optionals(integers(Int.self))).check { number in
///   #expect(number.map(String.init).flatMap { Int($0) } == number)
/// }
/// ```
public func optionals<D: IntoDomain>(_ values: D) -> Optionals<D.AsDomain> {
  Optionals(values: values.asDomain)
}

/// Optional values: made by `optionals(…)`.
public struct Optionals<D: Domain>: Domain, Refusing {
  let values: D

  var refusal: String? { Proptastic.refusal(of: values) }

  /// In an optional's span: a flag, and the value where it's set.
  public func draw(_ source: Source) -> D.Value? {
    let optional = source.open(.optional)
    defer { source.close(optional) }
    return source.flag(0.75) ? source.draw(values) : nil
  }
}
