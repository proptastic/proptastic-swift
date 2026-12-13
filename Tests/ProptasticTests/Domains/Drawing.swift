@testable import Proptastic

/// The value `domain` draws from the choices `text`, and the choices it drew, each with its bound.
func replayed<D: IntoDomain>(_ domain: D, _ text: String) throws -> (
  value: D.Value, choices: String
) {
  let source = Source.replay(try Choices(parsing: text))
  let value = source.draw(domain)
  return (value, source.choices.text)
}

/// `count` values of `domain`, drawn at random one after another from `seed`.
func sampled<D: IntoDomain>(_ domain: D, seed: UInt64, count: Int) -> [D.Value] {
  let source = Source.random(seed)
  return (0..<count).map { _ in source.draw(domain) }
}

/// Why `domain` has no values, as its property would say before drawing; nil when it has some.
func refusal<D: IntoDomain>(_ domain: D) -> String? {
  Proptastic.refusal(of: domain)
}
