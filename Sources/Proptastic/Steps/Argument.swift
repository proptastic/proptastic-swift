/// What one of a step's arguments is drawn from, in each place of `.step`: any domain, or a range
/// of numbers, as a property's draw takes; the ``Handles`` earlier steps kept, `.step("deposit",
/// accounts, amounts()) { … }`; or a domain the state gives, `fromState { (purse: Purse) in … }`
/// (decisions 105 and 106). Handles and `fromState` draw from what the run has done, so steps that
/// take one are drawn as the run takes them.
public protocol Argument<Value> {
  /// What the step takes.
  associatedtype Value

  /// How proptastic draws it for steps over a state of type `state`: made for proptastic's own
  /// use, so it may change in any release.
  @_documentation(visibility: internal)
  func drawer<S>(on state: S.Type) -> ArgumentDrawer<S, Value>
}

extension IntoDomain {
  /// A domain draws its value, whatever the state: what it draws is what the step takes.
  @_documentation(visibility: internal)
  public func drawer<S>(on state: S.Type) -> ArgumentDrawer<S, Value> {
    ArgumentDrawer(resolve: { drawn in try typed(drawn) }, draw: { source, _ in source.draw(self) })
  }
}

// A range is a step's argument as it is a domain: Swift needs each conditional conformance said.
extension ClosedRange: Argument where Bound: Ranged {}
extension Range: Argument where Bound: Ranged {}
extension PartialRangeFrom: Argument where Bound: Ranged {}
extension PartialRangeThrough: Argument where Bound: Ranged {}
extension PartialRangeUpTo: Argument where Bound: Ranged {}

/// How one of a step's arguments is drawn, and taken: what ``Argument`` gives proptastic, so a step
/// takes only what proptastic can draw. Made for proptastic's own use, so it may change in any
/// release.
@_documentation(visibility: internal)
public struct ArgumentDrawer<S, Value> {
  /// What one draw holds, which a failure shows and pins: a value, or the handle drawn.
  let draw: (Source, StepDrawing<S>?) -> Any
  /// The value the step takes for what was drawn, from the pool of the step being taken; it throws
  /// `NotLive` when a handle isn't, so the step is skipped.
  let resolve: (Any) throws -> Value
  /// The type a pin gives in its place, as a pin that gives another is told.
  var takes = String(describing: Value.self)
  /// Whether a pin's argument is of the type drawn in this place: one the step takes as it is,
  /// unless said.
  var gives: (Any) -> Bool
  /// Whether it draws from what the run has done, so the steps are drawn as the run takes them.
  var asItGoes = false
  /// Why it can't be drawn: a mistake made building it.
  var refusal: String?

  init(
    resolve: @escaping (Any) throws -> Value, draw: @escaping (Source, StepDrawing<S>?) -> Any
  ) {
    self.resolve = resolve
    self.draw = draw
    gives = { given in (try? resolve(given)) != nil }
  }
}

/// What a step drawn as the run takes it draws from: the state as the run reached the step, and
/// the handles the run kept.
struct StepDrawing<S> {
  let state: S
  let pool: Pool
}

/// `value` as a `T`; it throws when it's of another type.
func typed<T>(_ value: Any, as _: T.Type = T.self) throws -> T {
  guard let typed = value as? T else { throw Mismatched() }
  return typed
}

/// A value that isn't of the type it's read as.
struct Mismatched: Error {}

/// A step's argument drawn from the domain `domain` gives for the state, as it is when the run
/// reaches the step, so every value drawn is one the step can take: `.step("spend", fromState {
/// (purse: Purse) in integers(Int64.self).atLeast(1).atMost(purse.cents) }) { purse, cents in … }`.
/// The step's precondition is checked first, and a step it skips draws nothing, so the domain can
/// rely on it. The closure names the state's type, as `.step` can't tell Swift what it is. The
/// domain sees the state, not the step's other arguments: a value that depends on another is one
/// argument, drawn with `flatMap`. Its choices are the domain's own, so it shrinks as any draw, and
/// a pin gives the value, taken as written (decision 106). A domain with no values fails the step.
///
/// ```swift
/// struct Purse { var cents: Int64 = 100 }
///
/// let affordable = fromState { (purse: Purse) in
///   integers(Int64.self).atLeast(0).atMost(purse.cents)
/// }
/// let purse = steps { Purse() }
///   .step("spend", affordable) { purse, cents in purse.cents -= cents }
///   .invariant("never in debt") { purse in purse.cents >= 0 }
/// await forAll(purse).check()
/// ```
public func fromState<S, D: IntoDomain>(_ domain: @escaping (S) -> D) -> some Argument<D.Value> {
  FromState(domain: domain)
}

/// A step's argument drawn from a domain the state gives, made by `fromState`.
struct FromState<Given, D: IntoDomain>: Argument {
  let domain: (Given) -> D

  func drawer<S>(on state: S.Type) -> ArgumentDrawer<S, D.Value> {
    var drawer = ArgumentDrawer<S, D.Value>(resolve: resolved) { source, drawing in
      guard let state = drawing?.state as? Given else { return () }
      return drawn(source, domain(state))
    }
    drawer.asItGoes = true
    if ObjectIdentifier(S.self) != ObjectIdentifier(Given.self) {
      drawer.refusal =
        "fromState takes the steps' state, \(S.self), and this one takes \(Given.self)"
    }
    return drawer
  }

  /// A value of `domain`, from `source`; where the domain has no values, what says so, as the
  /// step then fails.
  private func drawn(_ source: Source, _ domain: D) -> Any {
    if let reason = refusal(of: domain) { return Empty(reason: reason) }
    return source.draw(domain)
  }

  /// What the step takes for `drawn`; it throws what the domain said where it had no values.
  private func resolved(_ drawn: Any) throws -> D.Value {
    if let empty = drawn as? Empty { throw empty }
    return try typed(drawn)
  }
}

/// What `fromState` drew where the domain the state gave has no values: the step fails, saying
/// why. A class, so it has no source form, and a pin falls back on the seed.
final class Empty: Error, CustomStringConvertible {
  let reason: String

  init(reason: String) {
    self.reason = reason
  }

  /// How a failure shows it in the step's place.
  var description: String { "…" }
}
