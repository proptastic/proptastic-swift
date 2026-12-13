/// A profile's rules, as the contract's `paths.profiles` has them (decision 120): the separator its
/// paths are joined with, the other one, which it draws inside a name, the hostile names it draws,
/// simplest first, and its edges, the paths that broke real tools.
struct Rules: Sendable {
  /// What its paths are joined with.
  let separator: Unicode.Scalar
  /// The separator it doesn't join with, which it draws inside a name.
  let other: Unicode.Scalar
  /// The hostile names it draws, the first the simplest.
  let hazards: [Hazard]
  /// Its edges, each a path its plain draw reaches.
  let edges: [String]

  /// The rules of `profile`.
  static func of(_ profile: PathProfile) -> Rules {
    switch profile {
    case .posix: posix
    case .windows: windows
    case .portable: portable
    }
  }

  /// The choices a name is drawn from under these rules, or none if it can't be: as a hostile name
  /// if it's one, so an edge such as `aux.txt`, which an ordinary name can spell too, shrinks among
  /// the devices.
  func choices(ofName name: [Unicode.Scalar]) -> [UInt64]? {
    for (index, hazard) in hazards.enumerated() {
      if let split = hazard.choices(of: name, other: other) {
        return split.name + [1, UInt64(index)] + split.rest
      }
    }
    return ordinaryChoices(name)
  }

  /// POSIX's rules: case and ignorable code points for macOS, whose file systems are POSIX's.
  static let posix = Rules(
    separator: "/", other: "\\",
    hazards: [.dotDot, .gitCase, .gitIgnorable, .normalization, .separators, .long],
    edges: [
      "..", "../../etc/passwd", ".Git/config", ".GIT/config", ".g\u{200C}it/config",
      "\u{FEFF}.git/config", "cafe\u{301}",
    ])

  /// Windows's rules: case, short names, devices and trailing dots and spaces, for NTFS.
  static let windows = Rules(
    separator: "\\", other: "/",
    hazards: [
      .dotDot, .gitCase, .gitShort, .device, .trailing, .normalization, .separators, .long,
    ],
    edges: [
      "..", "..\\..\\windows\\win.ini", ".Git\\config", "git~1\\config", "GIT~1\\config",
      ".git.\\config", ".git \\config", "CON", "con.txt", "NUL", "COM1", "LPT1.txt",
    ])

  /// Every hostile name either system has, joined as POSIX joins them.
  static let portable = Rules(
    separator: "/", other: "\\",
    hazards: [
      .dotDot, .gitCase, .gitIgnorable, .gitShort, .device, .trailing, .normalization,
      .separators, .long,
    ],
    edges: [
      "..", "../../etc/passwd", ".Git/config", ".g\u{200C}it/config", "git~1/config",
      ".git./config", "CON", "aux.txt", "COM1", "cafe\u{301}",
    ])
}
