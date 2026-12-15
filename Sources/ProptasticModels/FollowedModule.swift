/// `Followed`, ported (the Swift plan's Q10, as D10 ported it to Rust): the module TLC checks so a
/// stateful test can follow a spec, the spec as its author wrote it with a history variable
/// proptastic adds (decision 34). `last` records each step's action and arguments, `last' =
/// <<"Reserve", A>>`, so the state graph says which step each edge is, and a step the code silently
/// drops can't pass for one the spec didn't take. It records the past and constrains nothing, so
/// the spec allows the same behaviour of its own variables (Lamport and Merz, "Auxiliary Variables
/// in TLA+"). A spec that keeps `last` itself is checked as it is.
///
/// The spec's `Next` must be actions joined by `\/`, each perhaps under `\E`: `\E o \in Orders :
/// Reserve(o) \/ Execute(o)`. Any other shape is refused, saying where.
package struct FollowedModule: Equatable {
  /// The module's name, `<Spec>Followed`.
  package let name: String
  package let module: String
  package let config: String
  /// Whether proptastic added `last`.
  let added: Bool
  /// The actions `last` names, in the order `Next` has them: none when the spec keeps it itself.
  package let actions: [String]

  /// The names proptastic adds: to the module TLC checks, the one it dumps the graph of, and the
  /// one it judges a property's steps by when there's no graph.
  static let added: Set = [
    "last", "FollowedInit", "FollowedNext", "FollowedTLC", "FollowedStates", "traced",
    "TracedStates", "TracedLasts", "TracedSteps", "TracedInit", "TracedNext", "TracedVerdict",
    "TracedJudged",
  ]

  /// The most states a graph is dumped with: about 3 MB of `.dot`, as much as is worth committing
  /// (decision 110).
  static let mostStates = 10_000

  /// `mostStates` as a message says it.
  static let mostStatesSaid = "10,000"

  /// The module and config TLC checks for `spec`, given the config it's checked with, which names
  /// its `INIT` and `NEXT`; or why the spec can't be followed.
  package init(spec: String, config: String) throws(NotFollowable) {
    let source = Tokens.uncommented(spec)
    let tokens = Tokens.of(source)
    let module = try Self.moduleName(tokens)
    name = module + "Followed"
    guard !Self.declaresLast(tokens) else {
      self.module = Self.header(name, module) + "====\n"
      self.config = config
      added = false
      actions = []
      return
    }
    try Self.refuseClashes(tokens)
    let initial = try Self.configured(config, "INIT")
    let defined = try Self.definition(tokens, of: try Self.configured(config, "NEXT"))
    let relation = try NextParser(Array(source), defined).parse()
    var actions: [String] = []
    for action in relation.actions where !actions.contains(action) { actions.append(action) }
    self.module =
      Self.header(name, module) + "VARIABLE last\n\nFollowedInit == \(initial) /\\ last = "
      + "<<\"Init\">>\n\nFollowedNext == \(relation.followed)\n====\n"
    self.config = Self.replaced(
      Self.replaced(config, "INIT", "FollowedInit"), "NEXT", "FollowedNext")
    added = true
    self.actions = actions
  }

  private init(name: String, module: String, config: String, added: Bool, actions: [String]) {
    self.name = name
    self.module = module
    self.config = config
    self.added = added
    self.actions = actions
  }

  /// The module TLC dumps this one's graph from, `<Spec>Graph`: the same states and steps, and an
  /// invariant that stops TLC past `mostStates`, so a graph too big to commit isn't explored to the
  /// end only to be thrown away.
  var graph: FollowedModule {
    let spec = String(name.dropLast("Followed".count))
    let module =
      "---- MODULE \(spec)Graph ----\n\\* Written by proptastic: spec \(spec)'s graph, dumped "
      + "only up to \(Self.mostStatesSaid) states.\nEXTENDS \(name)\n\nFollowedTLC == "
      + "INSTANCE TLC\n\nFollowedStates == FollowedTLC!TLCGet(\"distinct\") <= "
      + "\(Self.mostStates)\n====\n"
    return FollowedModule(
      name: spec + "Graph", module: module, config: config + "INVARIANT FollowedStates\n",
      added: added, actions: actions)
  }

  /// The operator its config names after `keyword`, `NEXT FollowedNext`: what judges a step of
  /// the spec's, and its initial states.
  package func configured(_ keyword: String) throws(NotFollowable) -> String {
    try Self.configured(config, keyword)
  }

  private static func header(_ name: String, _ module: String) -> String {
    "---- MODULE \(name) ----\n\\* Written by proptastic: spec \(module), as checked for a "
      + "stateful test.\nEXTENDS \(module)\n\n"
  }

  /// `config` with the name after its first `keyword` as a word of its own replaced by `name`.
  static func replaced(_ config: String, _ keyword: String, _ name: String) -> String {
    let text = Array(config)
    let word = Array(keyword)
    for at in text.indices where text[at...].starts(with: word) {
      if at > 0, Words.inWord(text[at - 1]) { continue }
      let after = at + word.count
      let start = text[after...].firstIndex { character in !character.isWhitespace } ?? text.count
      let end =
        text[start...].firstIndex { character in !Words.inWord(character) }
        ?? text.count
      guard start > after, end > start else { continue }
      return String(text[..<start]) + name + String(text[end...])
    }
    return config
  }

  /// The module's name, from its `MODULE` line.
  private static func moduleName(_ tokens: [Token]) throws(NotFollowable) -> String {
    for (one, next) in zip(tokens, tokens.dropFirst()) where one.is("MODULE") && next.identifier {
      return next.text
    }
    throw NotFollowable(reason: "the spec has no MODULE line")
  }

  /// Whether a `VARIABLE` or `VARIABLES` declaration names `last`.
  private static func declaresLast(_ tokens: [Token]) -> Bool {
    tokens.indices.contains { at in
      (tokens[at].is("VARIABLE") || tokens[at].is("VARIABLES"))
        && declared(tokens, from: at + 1).contains("last")
    }
  }

  /// The names a declaration lists from token `from`: `a, b, c`.
  private static func declared(_ tokens: [Token], from: Int) -> [String] {
    var names: [String] = []
    var at = from
    while at < tokens.count, tokens[at].identifier {
      names.append(tokens[at].text)
      guard at + 1 < tokens.count, tokens[at + 1].is(",") else { break }
      at += 2
    }
    return names
  }

  /// Refused when the spec uses a name proptastic adds.
  private static func refuseClashes(_ tokens: [Token]) throws(NotFollowable) {
    guard let token = tokens.first(where: { token in added.contains(token.text) }) else { return }
    throw NotFollowable(
      reason: "the spec uses `\(token.text)` at line \(token.line), a name proptastic adds")
  }

  /// The operator the config names after `keyword`: `INIT Init`; refused for a `SPECIFICATION`,
  /// which proptastic can't add a history variable to.
  private static func configured(_ config: String, _ keyword: String) throws(NotFollowable)
    -> String
  {
    let words = Words.words(Substring(Tokens.uncommented(config)))
    var named: String?
    for (one, next) in zip(words, words.dropFirst()) {
      guard one != "SPECIFICATION" else {
        throw NotFollowable(
          reason: "the config names a SPECIFICATION: name its INIT and NEXT instead, which "
            + "proptastic can add a history variable to")
      }
      if one == keyword { named = next }
    }
    guard let named else { throw NotFollowable(reason: "the config names no \(keyword)") }
    return named
  }

  /// The tokens of `name`'s definition, from after its `==` to the next definition.
  private static func definition(_ tokens: [Token], of name: String) throws(NotFollowable)
    -> [Token]
  {
    let start = tokens.indices.dropLast().first { at in
      tokens[at].is(name) && tokens[at].first && tokens[at].column == 0 && tokens[at + 1].is("==")
    }
    guard let start else {
      throw NotFollowable(reason: "the spec has no definition `\(name) ==` at the start of a line")
    }
    let body = tokens[(start + 2)...]
    return Array(body.prefix { token in !startsDefinition(token) })
  }

  /// Whether `token` starts the next definition, or the module's end: first on its line, at its
  /// start, a name, `====` or `----`.
  private static func startsDefinition(_ token: Token) -> Bool {
    let rule = token.text.first == "=" || token.text.first == "-"
    return token.first && token.column == 0 && (rule || token.identifier)
  }
}
