/// An outcome `.unreachable(…)` says the draws can't reach, and why.
struct Unreachable: Equatable {
  let outcome: String
  let reason: String
}

/// A try that didn't follow the model, or whose model went wrong: its message, which the try fails
/// with as a check that threw it.
struct Unfollowed: Error, CustomStringConvertible {
  let description: String
  /// What keys it in place of its message's shape: for an answer the model doesn't give, the
  /// model, as every such answer fails from the same place, its message printing both answers,
  /// which a shorter input shortens.
  var key: String?
}

/// A model being followed (decisions 33, 37 and 77): the model, the outcomes `.unreachable` says
/// the draws can't reach and why, and what the tries reached, each outcome's count and the smallest
/// input that reached it. Each try's answer must be the one the model allows; once the tries pass,
/// every outcome the model names must have come up, or `.unreachable` say why it can't.
final class Following {
  let session: ModelSession
  let unreachable: [Unreachable]
  private(set) var counts: [String: Int] = [:]
  private(set) var smallest: [String: String] = [:]

  /// Follows `session`, with the outcomes `unreachable` names left out, each with why; refused
  /// when it names an outcome the model hasn't got.
  init(_ session: ModelSession, unreachable: [Unreachable]) throws(ModelFailure) {
    let named = session.hello.outcomes.map(\.name)
    if let unknown = unreachable.first(where: { said in !named.contains(said.outcome) }) {
      throw ModelFailure(
        description: "proptastic: the model \(session.hello.name) has no outcome "
          + "\(Escaping.quoted(unknown.outcome)): it has \(named.joined(separator: ", "))")
    }
    self.session = session
    self.unreachable = unreachable
  }

  /// One try: the model's answer for `values`, the try's draws, shown as `input`, then the code's,
  /// `answer`, which must be it. The outcome's count goes up, and its smallest input is kept.
  func tried(_ values: [any Encodable], shown input: String, answer: () throws -> any Encodable)
    throws
  {
    var sent: [ModelJSON] = []
    do throws(NotWritten) {
      for value in values { sent.append(try ModelJSON.written(value)) }
    } catch {
      throw Unfollowed(description: "the try's values couldn't be written as JSON: \(error.reason)")
    }
    let said = try session.ask(.array(sent))
    let did: ModelJSON
    do {
      did = try ModelJSON.written(try answer())
    } catch let unwritten as NotWritten {
      throw Unfollowed(
        description: "the code's answer couldn't be written as JSON: \(unwritten.reason)")
    }
    reached(said.outcome, by: input)
    guard !did.allows(said.answer) else { return }
    throw Unfollowed(
      description: "does not follow \(session.named) (\(session.kind))\n"
        + "model \(session.hello.name) said \(said.answer.shown), code said \(did.shown) "
        + "(outcome \(said.outcome))",
      key: "follows " + session.named)
  }

  /// Counts a try that reached `outcome`, keeping `input` when it's the smallest that has: the
  /// shorter, then the first in order, so the same tries keep the same one on every machine.
  private func reached(_ outcome: String, by input: String) {
    counts[outcome, default: 0] += 1
    let kept = smallest[outcome]
    if kept.map({ kept in Self.smaller(input, than: kept) }) ?? true { smallest[outcome] = input }
  }

  /// Whether `one` is smaller than `kept`: shorter, or as long and first in order.
  static func smaller(_ one: String, than kept: String) -> Bool {
    one.count < kept.count || (one.count == kept.count && one < kept)
  }

  /// Why `.unreachable` says `outcome` can't come up, if it does.
  func why(_ outcome: String) -> String? {
    unreachable.first { said in said.outcome == outcome }?.reason
  }

  /// How many tries reached any outcome.
  var tries: Int { counts.values.reduce(0, +) }
}
