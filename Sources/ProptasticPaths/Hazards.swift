import Proptastic

/// The longest name POSIX's `NAME_MAX` and NTFS allow, in characters.
let longest = 255

/// How many characters past one more than `longest` a long name may have.
let longExtra: UInt64 = 44

/// Windows's device names, which are the device in any folder and with any extension.
let devices = [
  "CON", "PRN", "AUX", "NUL", "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8",
  "COM9", "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
]

/// The code points HFS+ leaves out when it compares names, each a format character: the
/// zero-width non-joiner and joiner, the directional marks, embeddings and overrides, the
/// deprecated format characters and the zero-width no-break space.
let ignorables: [Unicode.Scalar] = [
  "\u{200C}", "\u{200D}", "\u{200E}", "\u{200F}", "\u{202A}", "\u{202B}", "\u{202C}", "\u{202D}",
  "\u{202E}", "\u{206A}", "\u{206B}", "\u{206C}", "\u{206D}", "\u{206E}", "\u{206F}", "\u{FEFF}",
]

/// Accented letters as NFC writes them, each one code point.
let composed: [[Unicode.Scalar]] = [["\u{E9}"], ["\u{FC}"], ["\u{F1}"], ["\u{E5}"]]

/// The same letters as NFD writes them, a letter and a combining mark.
let decomposed: [[Unicode.Scalar]] = [
  ["e", "\u{301}"], ["u", "\u{308}"], ["n", "\u{303}"], ["a", "\u{30A}"],
]

/// The folder every hazard on `.git` disguises.
let git = Array(".git".unicodeScalars)

/// The 8.3 short name NTFS gives `.git`.
let gitShortName = Array("git~1".unicodeScalars)

/// How many ways three letters can be cased.
let gitCases: UInt64 = 8

/// What a trailing run is made of, the dot first.
let trailers = Array(". ".unicodeScalars)

/// The most characters a trailing run has.
let mostTrailing = 3

/// A hostile name, by its word in the contract's `paths.profiles`.
enum Hazard: String, Sendable {
  /// `..`, the folder above: a path that climbs out of where it's put.
  case dotDot
  /// `.git` in another case, `.Git` first: the same folder where case is ignored.
  case gitCase
  /// `.git` with one code point HFS+ ignores in a name, a zero-width non-joiner first, before any
  /// of its characters or after them all: `.git` to macOS.
  case gitIgnorable
  /// `git~1`, the 8.3 short name NTFS gives `.git`, in any case.
  case gitShort
  /// A Windows device name, `CON` first, in capitals or lower case, and sometimes an extension,
  /// `CON.txt`, which Windows reads as the device all the same.
  case device
  /// The name, or `.git`, then one to three dots and spaces, `a.` first, which Windows strips:
  /// `.git.` is `.git` there.
  case trailing
  /// The name, ending in an accented letter, composed as NFC writes it or decomposed as NFD does,
  /// `a` and an e with an acute accent first: two names to code that compares code points, one to
  /// macOS.
  case normalization
  /// The name and another with the profile's other separator between them, `a\a` first: one name
  /// to POSIX, a folder and a name to Windows.
  case separators
  /// A name longer than `longest` characters, the most POSIX and NTFS allow in a name.
  case long

  /// A name, from `name`, an ordinary name drawn before it, which only some hazards use, and
  /// `other`, the separator the profile doesn't join with. The name comes first, so no hostile
  /// name is drawn from fewer choices than the ordinary name `a`, which is the simplest.
  func draw(_ source: Source, name: String, other: Unicode.Scalar) -> String {
    switch self {
    case .dotDot: ".."
    case .gitCase: cased(git, mask: 1 + source.even(gitCases - 2))
    case .gitIgnorable: ignoredInGit(source)
    case .gitShort: cased(gitShortName, mask: source.even(gitCases - 1))
    case .device: deviceName(source)
    case .trailing: trailed(source, name)
    case .normalization: accented(source, name)
    case .separators: name + String(other) + ordinaryName(source)
    case .long: longName(source)
    }
  }

  /// The choices this draws `name` from, or none if it can't draw it.
  func choices(of name: [Unicode.Scalar], other: Unicode.Scalar) -> Split? {
    switch self {
    case .dotDot: name == [".", "."] ? Split(rest: []) : Split?.none
    case .gitCase: caseOf(git, name).flatMap { mask in mask > 0 ? Split(rest: [mask - 1]) : nil }
    case .gitIgnorable: ignoredInGitChoices(name)
    case .gitShort: caseOf(gitShortName, name).map { mask in Split(rest: [mask]) }
    case .device: deviceChoices(name)
    case .trailing: trailingChoices(name)
    case .normalization: accentedChoices(name)
    case .separators: separatedChoices(name, other)
    case .long: longChoices(name)
    }
  }
}

/// A hostile name's choices: the ordinary name's drawn before it, then its own after the choice
/// of hazard.
struct Split: Equatable {
  /// The ordinary name's choices: by default those of `a`, the simplest, for a hazard that
  /// doesn't use the name.
  var name: [UInt64] = [0, 0]
  /// The hazard's own choices.
  let rest: [UInt64]
}
