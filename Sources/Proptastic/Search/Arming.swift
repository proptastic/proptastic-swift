extension Search {
  /// How `fuzz` arms one property's check for a coverage-guided search (the `search` binding,
  /// E21): through the environment of the test process it starts, as nothing else reaches into
  /// it. Not settings a person sets: `fuzz` sets these on the one process it runs a property's
  /// test in.
  struct Arming: Equatable {
    /// `PROPTASTIC_FUZZ`: the property's id, as the manifest has it; only its check searches.
    var property: String
    /// `PROPTASTIC_FUZZ_SEED`: the seed of the search's changes, a fresh one unless said.
    var seed: Seed?
    /// `PROPTASTIC_FUZZ_COVER`: the modules whose branches count, a comma between each; else the
    /// test's own module and, where its name ends `Tests`, the module it tests.
    var modules: Set<String>?
    /// `PROPTASTIC_FUZZ_INPUT_LIMIT`, in milliseconds: how long an input may run before it hangs.
    var limit = Watched.limit

    /// The variable that arms a search.
    static let variable = "PROPTASTIC_FUZZ"
    /// The variable that seeds it.
    static let seedVariable = "PROPTASTIC_FUZZ_SEED"
    /// The variable that names the modules covered.
    static let coverVariable = "PROPTASTIC_FUZZ_COVER"

    /// The variable that says how long an input may run.
    static let limitVariable = "PROPTASTIC_FUZZ_INPUT_LIMIT"

    /// The search `environment` arms, with its seed and modules; nil when none is, a blank
    /// variable counting as not set. A seed that isn't one is refused, as `PROPTASTIC_SEED`'s is.
    static func read(_ environment: [String: String]) throws(SettingError) -> Arming? {
      let said = { (name: String) -> String? in
        let value = environment[name]?.trimmingWhitespace()
        return value?.isEmpty == false ? value : nil
      }
      guard let property = said(variable) else { return nil }
      var arming = Arming(property: property)
      if let seed = said(seedVariable) {
        guard let parsed = Seed(parsing: seed) else {
          throw SettingError(Seed.refusal(of: seed, where: seedVariable))
        }
        arming.seed = parsed
      }
      arming.modules = said(coverVariable).map(modules(in:))
      arming.limit =
        said(limitVariable).flatMap(Int.init).map(Duration.milliseconds) ?? arming.limit
      return arming
    }

    /// The modules a comma-separated list names, each trimmed, a blank one left out.
    static func modules(in list: String) -> Set<String> {
      let names = list.split(separator: ",").map { String($0).trimmingWhitespace() }
      return Set(names.filter { !$0.isEmpty })
    }

    /// The modules covered for a test in `module`: those said, else the test's own module and,
    /// where its name ends `Tests`, the module it tests, as SwiftPM names a test target.
    func covered(testing module: String) -> Set<String> {
      if let modules { return modules }
      let tested = module.hasSuffix("Tests") ? String(module.dropLast("Tests".count)) : ""
      return Set([module, tested].filter { !$0.isEmpty })
    }
  }
}
