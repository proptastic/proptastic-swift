// The health checks page: a property whose check gives another outcome from the same choices,
// which `nondeterministic` warns of, and one whose drawing is slow, which `slow` warns of.
import Patterns
import Proptastic
import Testing

/// Enough rounds that drawing 100 credentials takes a few seconds in a debug build, so over a
/// second on fast CI too.
private let rounds = 500_000

/// A password as a login keeps it: salted, then stretched over many rounds of hashing, so that
/// each guess costs an attacker time, and so each draw too. The standard library has no password
/// hash, so this stretches with `Hasher`: a stand-in for the page, never a way to keep real
/// passwords. It keeps the password only so the page's first property can check against it.
struct Credential {
  let password: String
  let salt: Int
  let hash: Int

  static func of(_ password: String) -> Credential {
    var hasher = Hasher()
    hasher.combine(password)
    let salt = hasher.finalize()
    return Credential(password: password, salt: salt, hash: stretched(password, salt))
  }

  func matches(_ attempt: String) -> Bool {
    stretched(attempt, salt) == hash
  }
}

/// `password` and `salt` hashed, then the hash and the password hashed again, `rounds` times.
private func stretched(_ password: String, _ salt: Int) -> Int {
  var hash = salt
  for _ in 0..<rounds {
    var hasher = Hasher()
    hasher.combine(hash)
    hasher.combine(password)
    hash = hasher.finalize()
  }
  return hash
}

@Suite(.enabled(if: failingOnPurpose, "the page shows what it warns of, run by its test"))
struct HealthWarningTests {
  // snippet: nondeterministic
  @Test func anOrderIsPricedBelowItsTotal() async {
    let totals = integers().atLeast(10).atMost(10_000)
    await forAll(strings().ofLength(12), totals).check { order, total in
      #expect(Orders.priced(order, total) < total)
    }
  }
  // end snippet

  // snippet: health-slow
  @Test func aCredentialMatchesItsPassword() async {
    let passwords = strings().ofLength(atMost: 20)
    await forAll(passwords.map(Credential.of))
      .check { stored in #expect(stored.matches(stored.password)) }
  }
  // end snippet
}

@Suite struct HealthChecksTests {
  // snippet: health-slow-fixed
  @Test func aPasswordMatchesItsCredential() async {
    await forAll(strings().ofLength(atMost: 20)).check { password in
      let stored = Credential.of(password)
      #expect(stored.matches(password))
    }
  }
  // end snippet
}
