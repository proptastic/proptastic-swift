/// A model a property follows, `.follows(model) { … }` (decision 33): from `lean(…)`, the program
/// Lean's Lake built, or `command(…)`, any executable that speaks the model protocol. It runs once
/// for the property's every try, as a process of its own, saying for each try's values what the
/// code should answer and which of its outcomes that is.
public struct Model: Equatable, Sendable {
  /// What it runs.
  enum Program: Equatable, Sendable {
    /// An executable and its arguments.
    case command(executable: String, arguments: [String])
    /// A Lake project's executable: the project, or where models go when it's nil, and the
    /// model's name, which a skip says when the program can't start (decision 179).
    case lean(project: String?, executable: String, name: String)
  }

  let program: Program
}

/// A model in any language: an executable that speaks the model protocol, then its arguments,
/// `command("python3", "models/desk.py")`. A path is taken from the package's root, and a name
/// with no `/` is looked for on the `PATH`.
///
/// ```swift
/// // The leap-year rule, a program of the package's own that speaks the model protocol.
/// let rule = command(".build/debug/leap-model")
/// func isLeap(_ year: UInt32) -> Bool {
///   year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
/// }
///
/// await forAll(integers(UInt32.self).atLeast(1).atMost(3_000)).follows(rule, isLeap)
/// ```
public func command(_ executable: String, _ arguments: String...) -> Model {
  Model(program: .command(executable: executable, arguments: arguments))
}

/// A Lean model, which Lean's Lake built (decision 36), by its name: the program Lake built in
/// `models/lean`, `lean("TradingDesk")`, the program being the name in lower case with a hyphen
/// where a lower-case letter or a digit meets a capital, as `lake new` names one (`TradingDesk` is
/// `trading-desk`); `PROPTASTIC_MODELS` moves the directory. A model that isn't built skips the
/// property, naming how to build it, or fails it under `CI` or where
/// `PROPTASTIC_MODEL_UNAVAILABLE_SKIP=off` (decision 179).
///
/// ```swift
/// // What a test does to a counter, as the Lean model's `Op` reads it.
/// enum Op: String, Encodable {
///   case increment = "INCREMENT"
///   case reset = "RESET"
/// }
///
/// // The count after each operation, as the code under test says it.
/// func counts(_ ops: [Op]) -> [UInt64] {
///   var count: UInt64 = 0
///   return ops.map { op in
///     count = op == .increment ? count + 1 : 0
///     return count
///   }
/// }
///
/// // The model Lake built in models/lean, the program `counter`.
/// await forAll(lists(elements(Op.increment, Op.reset))).follows(lean("Counter"), counts)
/// ```
public func lean(_ name: String) -> Model {
  Model(program: .lean(project: nil, executable: Model.executable(for: name), name: name))
}

/// A Lean model by a Lake project's path, from the package's root, and the executable in it:
/// `lean("models/lean", "trading-desk")`, which a skip calls by its executable's name.
public func lean(_ project: String, _ executable: String) -> Model {
  Model(program: .lean(project: project, executable: executable, name: executable))
}

extension Model {
  /// The program Lake builds for a model: `Trading` is `trading`, `TradingDesk` `trading-desk`, as
  /// `lake new` names an executable.
  static func executable(for name: String) -> String {
    var out = ""
    var before: Character?
    for character in name {
      let meets = before.map { previous in previous.isLowercaseASCII || previous.isASCIIDigit }
      if meets ?? false, character.isUppercaseASCII { out.append("-") }
      out += character.isUppercaseASCII ? character.lowercased() : String(character)
      before = character
    }
    return out
  }
}

extension Character {
  /// Whether it's one of `a` to `z`.
  var isLowercaseASCII: Bool { isASCII && isLowercase }

  /// Whether it's one of `A` to `Z`.
  var isUppercaseASCII: Bool { isASCII && isUppercase }
}
