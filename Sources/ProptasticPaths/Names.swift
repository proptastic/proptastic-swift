import Proptastic

/// What a name is made of, in order: the first is the simplest.
let nameAlphabet = Array("abcdefghijklmnopqrstuvwxyz0123456789-_".unicodeScalars)

/// What an extension is made of.
let extensionAlphabet = Array("abcdefghijklmnopqrstuvwxyz".unicodeScalars)

/// The most characters an ordinary name has.
let mostName = 8

/// The most letters an extension has.
let mostExtension = 3

/// How often a name grows by another character.
let longerChance = 0.5

/// How often an ordinary name has an extension.
let extensionChance = 0.3

/// An ordinary name, without an extension: one to eight lower-case letters, digits, hyphens and
/// underscores, the first from `a`, so a name shrinks toward `a`.
func ordinaryName(_ source: Source) -> String {
  drawn(source, nameAlphabet, most: mostName)
}

/// An extension's one to three letters, without its dot.
func ordinaryExtension(_ source: Source) -> String {
  drawn(source, extensionAlphabet, most: mostExtension)
}

/// One of `alphabet`'s characters, its first the simplest.
func character(_ source: Source, _ alphabet: [Unicode.Scalar]) -> Unicode.Scalar {
  alphabet[Int(source.even(UInt64(alphabet.count - 1)))]
}

/// One to `most` characters of `alphabet`, each past the first after a flag.
func drawn(_ source: Source, _ alphabet: [Unicode.Scalar], most: Int) -> String {
  var out = String.UnicodeScalarView([character(source, alphabet)])
  while out.count < most && source.flag(longerChance) {
    out.append(character(source, alphabet))
  }
  return String(out)
}

/// The choices `ordinaryName` draws `text` from, or none if it can't.
func nameChoices(_ text: some Collection<Unicode.Scalar>) -> [UInt64]? {
  drawnChoices(text, nameAlphabet, most: mostName)
}

/// The choices `ordinaryExtension` draws `text` from, or none if it can't.
func extensionChoices(_ text: some Collection<Unicode.Scalar>) -> [UInt64]? {
  drawnChoices(text, extensionAlphabet, most: mostExtension)
}

/// The choice `character` draws `each` from, or none if `alphabet` hasn't it.
func characterChoice(_ each: Unicode.Scalar, _ alphabet: [Unicode.Scalar]) -> UInt64? {
  alphabet.firstIndex(of: each).map(UInt64.init)
}

/// The choices `drawn` draws `text` from, or none if it can't.
func drawnChoices(_ text: some Collection<Unicode.Scalar>, _ alphabet: [Unicode.Scalar], most: Int)
  -> [UInt64]?
{
  guard !text.isEmpty, text.count <= most else { return nil }
  var out: [UInt64] = []
  for (at, each) in text.enumerated() {
    guard let choice = characterChoice(each, alphabet) else { return nil }
    out += (at > 0 ? [1] : []) + [choice]
  }
  return out + (text.count < most ? [0] : [])
}

/// The choices an ordinary name, `a.txt`, is drawn from, or none if it isn't one: its name, no
/// hazard, then whether it has an extension, and the extension.
func ordinaryChoices(_ text: [Unicode.Scalar]) -> [UInt64]? {
  guard let dot = text.firstIndex(of: ".") else {
    return nameChoices(text).map { name in name + [0, 0] }
  }
  guard let name = nameChoices(text[..<dot]),
    let extensionPart = extensionChoices(text[(dot + 1)...])
  else { return nil }
  return name + [0, 1] + extensionPart
}
