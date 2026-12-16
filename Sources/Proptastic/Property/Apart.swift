/// The sources a property's draws are drawn from: one they all share, as a try draws them, or one
/// each, so one draw can be drawn afresh while the others are held (decision 60).
final class Apart {
  /// The one source every draw shares, or each draw's own, in order.
  private let sources: [Source]
  /// Where each draw started in the source it drew from, in order.
  private(set) var starts: [Int] = []
  /// How many draws have asked for their source.
  private var asked = 0

  init(_ sources: [Source]) {
    self.sources = sources
  }

  /// The source the next draw draws from: each draw asks once, in order. Past the last of
  /// `sources` it's the last, so one source serves every draw.
  func next() -> Source {
    let source = sources[min(asked, sources.count - 1)]
    source.measured.drawing(asked)
    asked += 1
    starts.append(source.mark)
    return source
  }
}
