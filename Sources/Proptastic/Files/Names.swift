/// The names the files are kept under, made the one way every edition makes them: a property's
/// files and folders (decision 90), a counterexample's id (decision 52), and a corpus entry's
/// file (`counterexamples.corpusNames`).
enum Names {
  /// The most characters of an id a name's readable part keeps.
  static let longest = 80

  /// The names Windows keeps for devices: no file or folder there may have one before a dot.
  private static let devices = Set(
    ["CON", "PRN", "AUX", "NUL"] + (0...9).flatMap { port in ["COM\(port)", "LPT\(port)"] })

  /// The name of every file or folder named after a property, made from its exact id or its
  /// corpus key, safe on every system and no other property's (the contract's `names`):
  /// `bank.BankAccountTest_aTransferWithAFeeKeepsTheTotal__-64373114`. It's a readable part, `-`,
  /// and the first 8 hex digits of the SHA-256 of the id exactly.
  ///
  /// The readable part keeps ASCII letters, digits, `.`, `_` and `-`, and writes `_` for each
  /// other code point; it keeps the last 80 at most, the end being where the test's name is; and
  /// it starts with `_` when it would be empty, start with `.` or `-`, or name a Windows device
  /// before its first `.`.
  static func name(_ id: String) -> String {
    let safe = id.unicodeScalars.map { scalar in kept(scalar) ? Character(scalar) : "_" }
    var readable = String(safe.suffix(longest))
    if readable.isEmpty || readable.hasPrefix(".") || readable.hasPrefix("-") || isDevice(readable)
    {
      readable = "_" + readable
    }
    return readable + "-" + SHA256.hex(id, digits: 8)
  }

  /// Whether a name's readable part keeps `scalar` as it is.
  private static func kept(_ scalar: Unicode.Scalar) -> Bool {
    // `_` is kept as it is by being what's written for the rest.
    ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar) || ("0"..."9").contains(scalar)
      || scalar == "." || scalar == "-"
  }

  /// Whether `readable`'s text before its first `.` is a name Windows keeps for a device, in any
  /// case: `CON`, `PRN`, `AUX`, `NUL`, `COM0` to `COM9` and `LPT0` to `LPT9`.
  static func isDevice(_ readable: String) -> Bool {
    devices.contains(String(readable.prefix { $0 != "." }).uppercased())
  }

  /// A counterexample's id, `c` and 8 hex digits: the first 8 of the SHA-256 of the property's
  /// exact id, a line feed, and `choices`, the choices' text as the counterexample file writes it
  /// (decision 52). Made once, when a counterexample is first saved, then kept (decision 67).
  static func counterexampleID(of property: String, _ choices: String) -> String {
    "c" + SHA256.hex(property + "\n" + choices, digits: 8)
  }

  /// Whether `word` is a counterexample's id: `c` and eight lower-case hex digits.
  static func isCounterexampleID(_ word: Substring) -> Bool {
    // `c` is a hex digit itself, so the whole word is held to them.
    word.first == "c" && word.count == 9
      && word.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) }
  }

  /// A corpus entry's file name: the first 16 hex digits of the SHA-256 of `choices=` and the
  /// choices' text, then `.txt`. Read from its file from then on, never worked out again.
  static func entry(_ choices: Choices) -> String {
    SHA256.hex("choices=" + choices.text, digits: 16) + ".txt"
  }

  /// The fingerprint of domains of `shape`, as the manifest's `domains` gives it: the first 16 hex
  /// digits of the SHA-256 of `proptastic.domains/v1 ` and the shape. An entry found under another
  /// fingerprint is stale.
  static func fingerprint(_ shape: String) -> String {
    SHA256.hex("proptastic.domains/v1 " + shape, digits: 16)
  }
}
