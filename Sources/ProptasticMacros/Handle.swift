/// Marks handles on a method of a `@StepBuilder` protocol (decision 105): values a step makes that
/// later steps use. With the handles' name alone, the step keeps what the method returns,
/// `@Handle("account") func open() -> Account`, shown `let account1 = open()`. With `on:`, the
/// parameters it lists are drawn from the handles, one the run kept and hasn't dropped, so the
/// step's typed method takes no domain for them: `@Handle("account", on: "from", "to") func
/// transfer(from: Account, to: Account, amount: Int64)`. A method that keeps and draws carries
/// both.
///
/// The step builder writes a reference for each name, `BankingStep.account(1)`, which its typed
/// pins take where a step drew a handle: `BankingStep.transfer(from: BankingStep.account(1), to:
/// BankingStep.account(2), amount: 5 as Int64)`. A name that isn't a word a number can follow, is a
/// keyword, is also a step's, or holds two types is a compile error, as is a parameter `on:` lists
/// that the method hasn't. Swift takes no attribute on a protocol requirement's parameter, so the
/// mark is on the method, listing the parameters by name.
@attached(peer)
public macro Handle(_ name: String, on parameters: String...) =
  #externalMacro(module: "ProptasticMacrosPlugin", type: "HandleMacro")
