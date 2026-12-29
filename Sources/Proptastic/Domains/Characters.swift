/// Strings' order of characters, the one every edition draws by: printable ASCII first, letters,
/// digits, then the rest; the controls; then every other Unicode scalar value, in order. A
/// character is one choice, its place in this order, so lowering the choice makes the character
/// plainer, and shrinking ends at `a`. A `Unicode.Scalar` is never a surrogate, so the order skips
/// them, as Java's and Rust's do.
///
/// At random a character leans to the edges, where text handling breaks; only the random draw
/// does, so a replay draws as it always did.
enum StringOrder {
  /// Printable ASCII, in strings' order: the letters, the digits, then the rest from the space on.
  static let ascii = Array(String.printableASCII.unicodeScalars)

  /// The everyday characters, printable ASCII, first in the order: a failure with fewer
  /// characters past them is simpler, however many choices it takes (decision 43).
  static let everyday = UInt64(ascii.count)

  /// The controls, after printable ASCII: U+0000 to U+001F, then U+007F.
  static let controls: UInt64 = 33

  /// The surrogates, which no `Unicode.Scalar` is.
  static let surrogates: UInt32 = 0x800

  /// The first surrogate.
  static let surrogate: UInt32 = 0xD800

  /// The bound a character's choice is drawn under, one less than every Unicode scalar value,
  /// 1,112,064.
  static let bound = everyday + controls + (0x11_0000 - 128 - UInt64(surrogates)) - 1

  /// The character at `index` in strings' order; past `bound`, where there's none, `a`, the
  /// simplest.
  static func scalar(at index: UInt64) -> Unicode.Scalar {
    if index < everyday {
      return ascii[Int(index)]
    }
    let past = index - everyday
    let point: UInt32
    if past < controls {
      point = past < 32 ? UInt32(past) : 0x7F
    } else {
      let above = 128 + UInt32(past - controls)
      point = above >= surrogate ? above + surrogates : above
    }
    return Unicode.Scalar(point) ?? "a"
  }

  /// The place of `scalar` in strings' order: the choice that draws it, the inverse of
  /// `scalar(at:)`.
  static func place(of scalar: Unicode.Scalar) -> UInt64 {
    place(ofPoint: scalar.value)
  }

  /// The place in strings' order of the scalar whose code point is `point`, which isn't a
  /// surrogate.
  static func place(ofPoint point: UInt32) -> UInt64 {
    if let place = ascii.firstIndex(where: { scalar in scalar.value == point }) {
      return UInt64(place)
    }
    // U+0000 to U+001F follow printable ASCII; U+007F, the last control, follows them, where the
    // rest's own reckoning below puts it too.
    if point <= 0x1F {
      return everyday + UInt64(point)
    }
    let above = point >= surrogate + surrogates ? point - surrogates : point
    return everyday + controls + UInt64(above) - 128
  }

  /// The places of `scalars` in strings' order with `skipped` left out, those left out dropped.
  static func placesLeft(in scalars: [Unicode.Scalar], skipping skipped: [UInt64]) -> [UInt64] {
    scalars.map(place(of:)).compactMap { place in
      // A place left out is dropped; one left in is where it would go, after those before it.
      let before = skipped.count { left in left < place }
      let through = skipped.count { left in left <= place }
      return before == through ? place - UInt64(before) : nil
    }
  }
}

/// A character's chance of being an edge character, at random.
let characterEdgeChance = 0.25

/// How often a string's first character, drawn as an edge, is one a spreadsheet reads as a
/// formula (decision 152).
let triggerChance = 1.0 / 8

/// Strings' order with some characters left out, drawn by index, so a left-out one is never
/// drawn and no shrink lands on one: nothing is filtered, and no try is discarded. With none left
/// out it draws exactly as `strings()` always has, an edge character one time in four (decision
/// 96). Drawn by itself it's a `Character`, one character as strings draw it (E26).
struct CodePoints: Domain, Equatable {
  /// The places left out, in strings' order, ascending.
  let skipped: [UInt64]
  /// The edge characters left in, as places in this order.
  let edges: [UInt64]
  /// The formula triggers left in, as places in this order.
  let triggers: [UInt64]
  /// A string's edges, each a character's place or a cluster's places, in the contract's order:
  /// the edge characters with the clusters among them.
  let inStrings: [[UInt64]]

  /// The characters its longest edge takes, so a string with room for it has room for every one.
  let longestEdge: Int

  /// Every character, as `strings()` draws them.
  static let all = CodePoints(skipping: [])

  /// The order without the places `skipped`, ascending.
  private init(skipping skipped: [UInt64]) {
    self.skipped = skipped
    edges = StringOrder.placesLeft(in: stringEdges, skipping: skipped)
    triggers = StringOrder.placesLeft(in: formulaTriggers, skipping: skipped)
    let singles = { (scalars: ArraySlice<Unicode.Scalar>) in
      StringOrder.placesLeft(in: Array(scalars), skipping: skipped).map { place in [place] }
    }
    let clusters = graphemeClusters.compactMap { cluster in
      let scalars = Array(cluster.unicodeScalars)
      let places = StringOrder.placesLeft(in: scalars, skipping: skipped)
      return places.count == scalars.count ? places : nil
    }
    inStrings =
      singles(stringEdges[..<clustersAt]) + clusters + singles(stringEdges[clustersAt...])
    longestEdge = inStrings.reduce(0) { longest, edge in max(longest, edge.count) }
  }

  /// A `Character`, one character of this order; at random, an edge character one time in four.
  func draw(_ source: Source) -> Character {
    Character(scalar(source))
  }

  /// A character of this order; at random, an edge character one time in four.
  func scalar(_ source: Source) -> Unicode.Scalar {
    let bound = StringOrder.bound - UInt64(skipped.count)
    let index = source.choiceOr(bound, likely: edges, chance: characterEdgeChance)
    return StringOrder.scalar(at: place(at: index))
  }

  /// A character of this order drawn plainly, leaning only to small places and the last, as any
  /// choice does: what a string draws after `lean`.
  func plain(_ source: Source) -> Unicode.Scalar {
    let bound = StringOrder.bound - UInt64(skipped.count)
    return StringOrder.scalar(at: place(at: source.choice(bound)))
  }

  /// Where a string's next character leans, at random: one time in four to an edge, one time in
  /// 8 of those a formula trigger when it's the first (decision 152), and a cluster written whole
  /// where the string has room for it, `room` characters with this one: each edge that fits as
  /// likely as another, so where a cluster doesn't, an edge character is drawn (decision 155).
  /// What it picks it writes ahead as the plain choices that draw it, a flag of 1 before each
  /// character after the first that `flagged` says is past the least length, so `plain` and the
  /// string's flags draw it as a plain draw would.
  func lean(_ source: Source, first: Bool, room: Int, flagged: (Int) -> Bool) {
    guard let picked = source.lean(characterEdgeChance, fitting(room).count) else { return }
    if first, let trigger = source.lean(triggerChance, triggers.count) {
      source.write([triggers[trigger]])
      return
    }
    let places = fitting(room)[picked]
    var choices = [places[0]]
    for (after, place) in places.enumerated().dropFirst() {
      if flagged(after) {
        choices.append(1)
      }
      choices.append(place)
    }
    source.write(choices)
  }

  /// The edges of at most `room` characters.
  private func fitting(_ room: Int) -> [[UInt64]] {
    room >= longestEdge ? inStrings : inStrings.filter { edge in edge.count <= room }
  }

  /// This order without `leftOut` as well.
  func without(_ leftOut: [Unicode.Scalar]) -> CodePoints {
    let places = Set(skipped + leftOut.map(StringOrder.place(of:)))
    return CodePoints(skipping: places.sorted())
  }

  /// The place in strings' order of `index` in this one.
  func place(at index: UInt64) -> UInt64 {
    var place = index
    for left in skipped {
      if left > place {
        break
      }
      place += 1
    }
    return place
  }
}

/// The characters a string domain draws from: an alphabet's, each as likely as another, the
/// first the simplest; or every character in strings' order. Either can leave some out, by index,
/// so a left-out character is never drawn and nothing is filtered (decision 96).
enum Letters: Equatable {
  /// An alphabet's characters, in the order given, one given twice drawn twice as often.
  case alphabet([Unicode.Scalar])
  /// Every character in strings' order, less any left out.
  case all(CodePoints)

  /// These characters without `leftOut`.
  func without(_ leftOut: [Unicode.Scalar]) -> Letters {
    switch self {
    case .alphabet(let alphabet):
      .alphabet(alphabet.filter { scalar in !leftOut.contains(scalar) })
    case .all(let all):
      .all(all.without(leftOut))
    }
  }

  /// Whether `scalar` is among these characters.
  func holds(_ scalar: Unicode.Scalar) -> Bool {
    switch self {
    case .alphabet(let alphabet): alphabet.contains(scalar)
    case .all(let all): !all.skipped.contains(StringOrder.place(of: scalar))
    }
  }

  /// Whether there's no character left to draw.
  var isEmpty: Bool {
    self == .alphabet([])
  }

  /// A character: an alphabet's by one even choice, or one of every character, leaning to the
  /// edges.
  func draw(_ source: Source) -> Unicode.Scalar {
    switch self {
    case .alphabet(let alphabet):
      alphabet[Int(source.even(UInt64(alphabet.count - 1)))]
    case .all(let all):
      all.scalar(source)
    }
  }
}
