import Proptastic

// Each hazard's draw and the choices it says for a name (decision 120): each a rule, never a
// list, drawing a name from an ordinary name drawn before it and its own choices, the simplest
// first.

/// `text`, ASCII, with its letters in capitals where `mask`'s bits say, the first lowest.
func cased(_ text: [Unicode.Scalar], mask: UInt64) -> String {
  var letter: UInt64 = 0
  var out = String.UnicodeScalarView()
  for each in text {
    let isLetter = ("a"..."z").contains(each)
    out.append(isLetter && (mask >> letter) & 1 == 1 ? uppercased(each) : each)
    letter += isLetter ? 1 : 0
  }
  return String(out)
}

/// The mask `cased` makes `name` from `text` with, if any does.
func caseOf(_ text: [Unicode.Scalar], _ name: [Unicode.Scalar]) -> UInt64? {
  (0..<gitCases).first { mask in Array(cased(text, mask: mask).unicodeScalars) == name }
}

/// `each` in capitals, where it's an ASCII letter.
func uppercased(_ each: Unicode.Scalar) -> Unicode.Scalar {
  ("a"..."z").contains(each) ? Unicode.Scalar(UInt8(each.value) - 32) : each
}

/// `.git` with one of `ignorables` before any of its characters or after them all.
func ignoredInGit(_ source: Source) -> String {
  let ignorable = ignorables[Int(source.even(UInt64(ignorables.count - 1)))]
  let at = Int(source.even(UInt64(git.count)))
  return String(String.UnicodeScalarView(git[..<at] + [ignorable] + git[at...]))
}

/// The choices `ignoredInGit` draws `name` from: which ignorable, and where.
func ignoredInGitChoices(_ name: [Unicode.Scalar]) -> Split? {
  for (index, ignorable) in ignorables.enumerated() {
    guard let at = name.firstIndex(of: ignorable) else { continue }
    if Array(name[..<at] + name[(at + 1)...]) == git {
      return Split(rest: [UInt64(index), UInt64(at)])
    }
  }
  return nil
}

/// One of `devices`, in capitals or lower case, sometimes with an extension.
func deviceName(_ source: Source) -> String {
  let device = devices[Int(source.even(UInt64(devices.count - 1)))]
  let named = source.even(1) == 0 ? device : device.lowercased()
  guard source.flag(extensionChance) else { return named }
  return named + "." + ordinaryExtension(source)
}

/// The choices `deviceName` draws `name` from.
func deviceChoices(_ name: [Unicode.Scalar]) -> Split? {
  let dot = name.firstIndex(of: ".")
  let named = Array(name[..<(dot ?? name.count)])
  let upper = named.map(uppercased)
  guard let index = devices.firstIndex(where: { device in Array(device.unicodeScalars) == upper })
  else { return nil }
  let lower = Array(devices[index].lowercased().unicodeScalars)
  guard let cased = [upper, lower].firstIndex(of: named) else { return nil }
  let device = [UInt64(index), UInt64(cased)]
  guard let dot else { return Split(rest: device + [0]) }
  return extensionChoices(name[(dot + 1)...]).map { extensionPart in
    Split(rest: device + [1] + extensionPart)
  }
}

/// The name, or `.git`, then one to three of `trailers`.
func trailed(_ source: Source, _ name: String) -> String {
  let base = source.even(1) == 0 ? name : String(String.UnicodeScalarView(git))
  return base + drawn(source, trailers, most: mostTrailing)
}

/// The choices `trailed` draws `name` from.
func trailingChoices(_ name: [Unicode.Scalar]) -> Split? {
  var end = name.count
  while end > 0 && trailers.contains(name[end - 1]) {
    end -= 1
  }
  let base = Array(name[..<end])
  guard let trail = drawnChoices(name[end...], trailers, most: mostTrailing) else { return nil }
  if base == git {
    return Split(rest: [1] + trail)
  }
  return nameChoices(base).map { named in Split(name: named, rest: [0] + trail) }
}

/// The name, then one of the accented letters, as NFC or NFD writes it.
func accented(_ source: Source, _ name: String) -> String {
  let letter = Int(source.even(UInt64(composed.count - 1)))
  let forms = source.even(1) == 0 ? composed : decomposed
  return name + String(String.UnicodeScalarView(forms[letter]))
}

/// The choices `accented` draws `name` from.
func accentedChoices(_ name: [Unicode.Scalar]) -> Split? {
  for letter in composed.indices {
    for (form, accent) in [composed[letter], decomposed[letter]].enumerated()
    where Array(name.suffix(accent.count)) == accent {
      if let head = nameChoices(name.dropLast(accent.count)) {
        return Split(name: head, rest: [UInt64(letter), UInt64(form)])
      }
    }
  }
  return nil
}

/// The choices the separators hazard draws `name` from: two names with `other` between them.
func separatedChoices(_ name: [Unicode.Scalar], _ other: Unicode.Scalar) -> Split? {
  guard let at = name.firstIndex(of: other), let first = nameChoices(name[..<at]),
    let second = nameChoices(name[(at + 1)...])
  else { return nil }
  return Split(name: first, rest: second)
}

/// A name of 256 to 300 of `nameAlphabet`'s characters.
func longName(_ source: Source) -> String {
  let length = longest + 1 + Int(source.even(longExtra))
  let characters = (0..<length).map { _ in character(source, nameAlphabet) }
  return String(String.UnicodeScalarView(characters))
}

/// The choices `longName` draws `name` from.
func longChoices(_ name: [Unicode.Scalar]) -> Split? {
  let extra = name.count - longest - 1
  guard extra >= 0, extra <= longExtra else { return nil }
  var rest = [UInt64(extra)]
  for each in name {
    guard let choice = characterChoice(each, nameAlphabet) else { return nil }
    rest.append(choice)
  }
  return Split(rest: rest)
}
