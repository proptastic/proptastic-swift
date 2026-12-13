/// What a part of a pattern draws: a character, a sequence, a choice or a repeat. Each
/// alternative, repeat and character is one choice, so a counterexample shrinks as any other draw
/// does: to the first alternative, the fewest repeats, and each character to the simplest its
/// class holds.
indirect enum PatternNode {
  /// One character of a class.
  case characters(PatternClass)
  /// Each part in turn.
  case sequence([PatternNode])
  /// One of the alternatives, each as likely as another, the first the simplest.
  case either([PatternNode])
  /// The node repeated.
  case repeated(PatternNode, Repeat)

  /// The literal `point`, a class of one.
  static func literal(_ point: UInt32) -> PatternNode {
    .characters(PatternClass(ScalarSet([point...point])))
  }

  /// What this part draws, written to the end of `drawn`.
  func draw(_ source: Source, into drawn: inout String.UnicodeScalarView) {
    switch self {
    case .characters(let characters):
      drawn.append(characters.draw(source))
    case .sequence(let parts):
      for part in parts {
        part.draw(source, into: &drawn)
      }
    case .either(let alternatives):
      let picked = Int(source.even(UInt64(alternatives.count - 1)))
      alternatives[picked].draw(source, into: &drawn)
    case .repeated(let node, let times):
      times.draw(node, source, into: &drawn)
    }
  }
}

/// How many times a part repeats: at least `least`, and at most `most`, or with no most.
struct Repeat: Equatable {
  /// The fewest times.
  let least: Int
  /// The most times, nil for no most.
  let most: Int?

  /// `node` at least `least` times, then each time more with a flag, as a string's characters
  /// are, so it's `least` and about 7 more, and with no most at most 100 more.
  func draw(_ node: PatternNode, _ source: Source, into drawn: inout String.UnicodeScalarView) {
    let most = most ?? least + maxSize
    var times = 0
    while times < least || (times < most && source.flag(moreChance)) {
      node.draw(source, into: &drawn)
      times += 1
    }
  }
}
