import Foundation

/// `PROPTASTIC_COLOR`: whether what proptastic prints is in colour (decision 22).
enum ColorChoice: String, Equatable, Sendable {
  case auto, always, never
}

/// Colour where a person reads it rendered, and nothing for anyone else (decision 22; the `colour`
/// binding, E5). proptastic writes its lines plain, then paints the shapes it knows: colour is only
/// ever added, so stripping it gives back the plain text byte for byte, and mutastic and an agent,
/// which read plain text, lose nothing. The palette and its roles are mutastic's: red only on the
/// word that says something failed, green on the word that says it passed, bold on the test's name and the input, cyan on what to copy,
/// dim on labels and comments, amber on a `!` warning.
enum Colour {
  /// What failed: only the word that says so.
  static let red = "1;31"
  /// A warning.
  static let amber = "33"
  /// What passed: only the word that says so.
  static let green = "32"
  /// What to copy: the seed, the pin line, the rerun command.
  static let cyan = "36"
  /// The test's name and the input.
  static let bold = "1"
  /// A label, or a comment.
  static let dim = "2"

  /// Whether proptastic's lines are painted, as `choice` says: for `auto`, as `environment` says,
  /// `reading` being whether an agent or mutastic reads the output. `auto` is plain when
  /// `NO_COLOR` is set, `TERM` is `dumb`, or someone is reading; else `FORCE_COLOR` decides when
  /// it's set, colouring unless it says `0` or `false`; else it colours when `TERM` is set (S11).
  /// Never because stdout is a terminal: SwiftPM pipes a test's output, so it never is, and sets
  /// `NO_COLOR` when its own output is piped; `xcodebuild` gives a test a terminal but
  /// `TERM=dumb`.
  static func on(_ choice: ColorChoice, environment: [String: String], reading: Bool) -> Bool {
    switch choice {
    case .always: return true
    case .never: return false
    case .auto:
      let set = { (name: String) in environment[name].flatMap { $0.isEmpty ? nil : $0 } }
      if reading || set("NO_COLOR") != nil || set("TERM") == "dumb" { return false }
      if let force = set("FORCE_COLOR") { return force != "0" && force.lowercased() != "false" }
      return set("TERM") != nil
    }
  }

  /// `text` with each shape proptastic prints painted; a line of no shape it knows as it is.
  static func painted(_ text: String) -> String {
    var painter = Painter()
    return text.split(separator: "\n", omittingEmptySubsequences: false)
      .map { line in painter.line(String(line)) }.joined(separator: "\n")
  }

  /// `text` in `sgr`, then the colour reset; nothing to paint stays nothing.
  static func code(_ sgr: String, _ text: some StringProtocol) -> String {
    text.isEmpty ? "" : "\u{1b}[\(sgr)m\(text)\u{1b}[0m"
  }
}

/// The painter's place in a block: the fact whose stacked value lines follow, or a `!` warning
/// whose lines go on four spaces in.
struct Painter {
  var key: String?
  var warning = false

  /// One line, painted as its shape and the lines before it say.
  mutating func line(_ line: String) -> String {
    if let fact = Shapes.fact(line) {
      self = Painter(key: fact.key)
      return fact.indent + Colour.code(Colour.dim, fact.key + ":") + value(of: fact.key, fact.value)
    }
    let continued = line.hasPrefix("    ")
    if let key, continued { return value(of: key, line) }
    key = nil
    if !(warning && continued) { warning = Shapes.isWarning(line) }
    if warning { return indented(line) { Colour.code(Colour.amber, $0) } }
    return Shapes.header(line) ?? Shapes.exhaustible(line) ?? line
  }

  /// A fact's value, as its key says: what to copy cyan, anything else bold; a comment after it
  /// dim. A blank one stays blank, as there's nothing to paint.
  private func value(of key: String, _ value: some StringProtocol) -> String {
    let sgr = ["pin it", "replay", "rerun"].contains(key) ? Colour.cyan : Colour.bold
    return indented(value) { shown in
      if shown.hasPrefix("// ") { return Colour.code(Colour.dim, shown) }
      guard let comment = shown.range(of: "  // ") else { return Colour.code(sgr, shown) }
      let before = shown[..<comment.lowerBound]
      return Colour.code(sgr, before) + Colour.code(Colour.dim, shown[comment.lowerBound...])
    }
  }

  /// `line`'s leading spaces, then the rest as `paint` paints it.
  private func indented(_ line: some StringProtocol, _ paint: (Substring) -> String) -> String {
    let shown = line.drop { $0 == " " }
    return String(line[..<shown.startIndex]) + paint(Substring(shown))
  }
}
