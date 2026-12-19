/// A type of your own that says its TLA+ value itself, for a spec a stateful test follows (the
/// `tlaValues` binding, E30): `var tla: String { "[id |-> \(id), held |-> {}]" }`, written as TLC
/// prints a value, a number, a `"string"`, `TRUE` or `FALSE`, a model value's name, a sequence
/// `<<…>>`, a set `{…}`, a function `(a :> 1 @@ b :> 2)` or a record `[a |-> 1]`. A state's value
/// that isn't one is compared as a model's JSON writes it through `Codable`; one that is is
/// compared as it says, wherever it's held, and a step's argument as well.
public protocol TLAValue {
  /// The value, as TLC prints one.
  var tla: String { get }
}

extension TLA {
  /// `value`'s variables, each by its name, written as a model's JSON writes them, without a sum
  /// type's tag, and a ``TLAValue`` as it says: refused unless they're a struct or a map.
  static func state(of value: any Encodable) throws(NotTLA) -> TLAState {
    let written: ModelJSON
    do {
      written = try ModelJSON.$forTLA.withValue(true) { try ModelJSON.writing(value) }
    } catch let refused as NotTLA {
      throw refused
    } catch {
      throw NotTLA(reason: "spec(…)'s variables couldn't be written: \(error)")
    }
    guard case .object(let members) = written else {
      throw NotTLA(
        reason: "spec(…)'s variables are a struct or a map of each variable's value, and they "
          + "gave \(written.shown)")
    }
    let named = members.map { member in (member.name, TLA(member.value)) }
    return Dictionary(named, uniquingKeysWith: { _, last in last })
  }

  /// A ``TLAValue``'s value, as a model's JSON writes it: what its text reads as.
  static func json(of value: any TLAValue) throws(NotTLA) -> ModelJSON {
    try read(value.tla).json
  }
}
