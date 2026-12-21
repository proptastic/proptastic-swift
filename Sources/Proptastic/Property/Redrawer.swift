/// A shrunk failure's property, run again on choices with parts drawn afresh: what the explain
/// phase says beyond decision 60's draws, the parts of a value that didn't matter left out
/// (decision 192) and a draw said by an earlier one it follows (decision 193). The pin line keeps
/// every value.
struct Redrawer {
  /// The shrunk failure: its choices, the run's seed and how it failed.
  let shrunk: Explained
  /// How many times each part, or each relation's earlier draw, is drawn afresh.
  let redraws: Int
  /// The property's draws from a source, each value in order.
  let values: (Source) -> [Any]
  /// The property run on a source's draws: what the try did.
  let tried: (Source) async -> Redrawn

  /// The fewest counted tries that say anything: half the redraws, rounded up.
  var fewest: Int { (redraws + 1) / 2 }

  /// The shrunk choices.
  var choices: [Choice] { shrunk.choices.choices }

  /// Each draw's value and the spans of what `choices` draw, as a try draws them.
  func drawn(_ choices: [Choice]) -> (values: [Any], spans: Spans) {
    let source = Source.spanned(choices)
    let values = values(source)
    return (values, source.typed.spans)
  }

  /// Each draw's value as `choices` draw it.
  func values(of choices: [Choice]) -> [Any] {
    values(.replay(choices))
  }
}

/// What a try with parts drawn afresh did.
enum Redrawn {
  /// A filter or an assumption rejected it, so it isn't counted.
  case rejected
  /// It passed, or failed some other way.
  case passed
  /// It failed the same way, drawing these values.
  case failed([Any])
}

extension Property {
  /// Each draw of `shrunk` as the explain phase says it, where that isn't its value: with its
  /// parts that didn't matter left out (decision 192), or by an earlier draw it follows
  /// (decision 193); nil for the rest, and nothing when the run makes no redraws. The draws at
  /// `free` fail whatever their value (decision 60), so are said as they are.
  func general(
    _ shrunk: Explained, free: [Int], _ run: Run,
    _ body: @escaping (repeat each Value) throws -> Void
  ) async -> [Spelled?] {
    let redrawer = redrawing(shrunk, redraws: run.settings.redraws, run, body)
    guard redrawer.redraws > 0 else { return [] }
    let values = redrawer.values(of: redrawer.choices)
    let ways = await redrawer.partsLeftOut(besides: free)
    var general: [Spelled?] = values.indices.map { draw in
      draw < ways.count && !ways[draw].isEmpty ? shown(values[draw]).elided(ways[draw]) : nil
    }
    let kept = values.indices.map { draw in free.contains(draw) || general[draw] != nil }
    let said = await redrawer.related(Related(values: values, names: names, kept: kept))
    for (draw, relation) in said.enumerated() where relation != nil {
      general[draw] = relation.map(Spelled.text)
    }
    return general
  }

  /// The property's redrawer for `shrunk`, each part drawn afresh `redraws` times.
  func redrawing(
    _ shrunk: Explained, redraws: Int, _ run: Run,
    _ body: @escaping (repeat each Value) throws -> Void
  ) -> Redrawer {
    Redrawer(
      shrunk: shrunk, redraws: redraws, values: { source in drawn(repeat each draw(source)) },
      tried: { source in
        let input = draw(source)
        guard source.rejected == nil, source.refusal == nil else { return .rejected }
        switch await run.attempt(nil, { try body(repeat each input) }) {
        case .discarded: return .rejected
        case .failed(let fault) where fault.same(shrunk.fault):
          return .failed(drawn(repeat each input))
        default: return .passed
        }
      })
  }
}
