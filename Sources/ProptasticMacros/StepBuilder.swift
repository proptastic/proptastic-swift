/// Makes typed steps and typed pins of a protocol of steps (decision 38, the `stepBuilder`
/// binding, E12): beside `protocol Banking` it writes `BankingSteps`, a typed method per method of
/// the protocol that takes a domain per argument and calls that method on the state, and
/// `BankingStep`, an enum with no cases holding a static function per step that pins it, as a
/// failure's `pin it:` line writes it.
///
/// ```swift
/// @StepBuilder
/// protocol Banking {
///   mutating func deposit(to account: String, amount: Int64)
///   mutating func withdraw(from account: String, amount: Int64)
/// }
///
/// struct Bank: Banking {
///   var balances: [String: Int64] = [:]
///
///   mutating func deposit(to account: String, amount: Int64) {
///     balances[account, default: 0] += amount
///   }
///
///   mutating func withdraw(from account: String, amount: Int64) {
///     if balances[account, default: 0] >= amount { balances[account, default: 0] -= amount }
///   }
/// }
///
/// let (people, amounts) = (elements("alice", "bob"), integers(Int64.self).atLeast(1).atMost(100))
/// let bank = BankingSteps.steps { Bank() }
///   .deposit(to: people, amount: amounts)
///   .withdraw(from: people, amount: amounts)
///   .invariant("no account is overdrawn") { bank in bank.balances.values.allSatisfy { $0 >= 0 } }
/// await forAll(bank).example(BankingStep.deposit(to: "alice", amount: 1)).check()
/// ```
///
/// Each method that isn't static is a step, named as it is; a step draws and shrinks exactly as
/// the same step written by hand with `.step(…)`, and a typed pin replays as the pin by its name
/// does. A method that can't be a step is a compile error saying why: overloaded, as a pin names a
/// step by its name; named `steps`, `step`, `when` or `invariant`; generic; `async`; past six
/// arguments; or with an argument that's variadic, `inout` or names `Self`. A protocol with
/// primary associated types, or with no method, is refused.
///
/// `@Handle` marks handles on a method (decision 105): `@Handle("account") func open() -> Account`
/// keeps what the step returns, and `@Handle("account", on: "from")` draws the parameter `from`
/// from the handles, so the typed method takes no domain for it. `BankingStep` then holds a
/// reference per name, `BankingStep.account(1)`, which a typed pin takes where the step drew a
/// handle.
@attached(peer, names: suffixed(Steps), suffixed(Step))
public macro StepBuilder() =
  #externalMacro(module: "ProptasticMacrosPlugin", type: "StepBuilderMacro")
