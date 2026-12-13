/// The edge characters, the likeliest to break text handling first, as Java's and Rust's, in the
/// contract's order (decisions 143, 144, 147, 152 and 156).
let stringEdges: [Unicode.Scalar] = [
  // where escapes and separators live
  "\\", "|", "\"", "'", "/", ",", ";", "%", "&", "<", ">",
  // whitespace other than the space, which ASCII already has
  "\t", "\n", "\r", "\u{b}", "\u{c}", "\u{85}", "\u{a0}", "\u{1680}", "\u{2000}", "\u{200b}",
  "\u{2028}", "\u{2029}", "\u{3000}", "\u{feff}",
  // the ends of ASCII and Latin-1
  "\u{0}", "\u{1f}", "\u{7f}", "\u{80}", "\u{9f}", "\u{ff}",
  // past the Basic Multilingual Plane, and the last characters inside it
  "\u{10000}", "\u{1f600}", "\u{1f468}", "\u{10ffff}", "\u{fffd}", "\u{ffff}",
  // combining marks and joiners, which attach to the character before them
  "\u{301}", "\u{308}", "\u{327}", "\u{20dd}", "\u{200c}", "\u{200d}", "\u{fe0f}",
  // bidi controls and right-to-left letters
  "\u{202e}", "\u{202d}", "\u{200f}", "\u{2066}", "\u{5d0}", "\u{627}",
  // letters whose case mapping changes their length or crosses scripts (decision 143)
  "ß", "İ", "ı", "Σ", "ς", "\u{212a}", "ſ", "ﬁ", "ǅ",
  // what regular expressions and templates read as syntax (decision 144)
  "$", "{", "}", "(", ")", "[", "]", ".", "*", "+", "?", "^", "`",
  // digits other than ASCII's (decision 147)
  "٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩", "०", "０", "１", "²",
  // what a spreadsheet reads as a formula, besides `+` (decision 152)
  "=", "-", "@", "＝",
  // characters that look like others, or fold to them (decision 156)
  "ᴮ", "Ａ", "ℌ", "а", "Α",
]

/// What a spreadsheet reads as a formula when a cell starts with it, each as likely as another.
let formulaTriggers: [Unicode.Scalar] = ["=", "+", "-", "@", "＝", "\t", "\r"]

/// Where a string's edges put the grapheme clusters: after the formula triggers, before the
/// confusables (decision 155).
let clustersAt = 90

/// Grapheme clusters, what a person sees as one character written as several: a family joined by
/// zero-width joiners, a flag of two regional indicators, a thumb and a skin tone, and a keycap
/// (decision 155). Code that cuts text by scalars leaves half of one.
let graphemeClusters: [String] = [
  "\u{1f468}\u{200d}\u{1f469}\u{200d}\u{1f467}",
  "\u{1f1fa}\u{1f1f8}",
  "\u{1f44d}\u{1f3fd}",
  "1\u{fe0f}\u{20e3}",
]

/// Whitespace, as `nonBlank()` knows it: Unicode's White_Space characters and the four separators
/// below the space, U+001C to U+001F, so a string of none but these is blank in every edition's
/// sense, Swift's `allSatisfy(\.isWhitespace)` among them (decision 96).
let whitespaceScalars: [Unicode.Scalar] = [
  "\t", "\n", "\u{b}", "\u{c}", "\r", "\u{1c}", "\u{1d}", "\u{1e}", "\u{1f}", " ", "\u{85}",
  "\u{a0}", "\u{1680}", "\u{2000}", "\u{2001}", "\u{2002}", "\u{2003}", "\u{2004}", "\u{2005}",
  "\u{2006}", "\u{2007}", "\u{2008}", "\u{2009}", "\u{200a}", "\u{2028}", "\u{2029}", "\u{202f}",
  "\u{205f}", "\u{3000}",
]

/// Line breaks, as `singleLine()` knows them: Unicode's mandatory breaks, line feed, the vertical
/// tab, form feed, carriage return, next line and the line and paragraph separators (decision
/// 96).
let lineBreaks: [Unicode.Scalar] = ["\n", "\u{b}", "\u{c}", "\r", "\u{85}", "\u{2028}", "\u{2029}"]
