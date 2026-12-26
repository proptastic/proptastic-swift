/// The numbers in order of size: 0, 1, -1, 2, -2.
enum NumberOrder {
  static func number(at rank: Int) -> Int32 {
    let half = Int32((rank + 1) / 2)
    return rank % 2 == 1 ? half : -half
  }

  static func rank(of number: Int32) -> Int {
    2 * Int(number.magnitude) - (number > 0 ? 1 : 0)
  }

  /// An input's size: 1 for each node, and each number's place in the order above.
  static func size(_ input: TreeInput) -> Int {
    let nodes = input.trees.flatMap(\.entries).map { entry in
      1 + rank(of: entry.key) + rank(of: entry.value)
    }
    return (nodes + input.numbers.map(rank)).reduce(0, +)
  }
}

/// What a red-black subtree has to be: how many black nodes are on each way down, and whether its
/// top may be red.
struct TreeForm: Hashable {
  let height: Int
  let mayBeRed: Bool
}

/// The smallest failures, by trying every input in order of size: our own check that a bug is the
/// paper's, whose answers came from a search of the same kind. Every valid tree of each size,
/// kept, as larger ones hold them.
///
/// Where the paper has no answer the smallest failures are large, so there the trees' values are
/// all 0. Those bugs only move whole entries or change colours, so a value never decides whether
/// one fails, and a failure with any other value isn't a smallest one.
final class TreeShelf: Shelf {
  /// Where a subtree's keys are, its size and its form, nil for a search tree's.
  private struct Place: Hashable {
    let low: Int32
    let high: Int32
    let size: Int
    let form: TreeForm?
  }

  /// A top a subtree may have, and the form its branches then have.
  private struct Top {
    let colour: TreeColour?
    let below: TreeForm?
  }

  private struct Whole: Hashable {
    let size: Int
    let isColoured: Bool
  }

  /// Whether every value in them is 0.
  private let zeroes: Bool
  private var whole: [Whole: [KeyedTree]] = [:]
  private var parts: [Place: [KeyedTree]] = [:]

  init(zeroes: Bool) {
    self.zeroes = zeroes
  }

  convenience init() {
    self.init(zeroes: false)
  }

  private func trees(_ size: Int, _ isColoured: Bool) -> [KeyedTree] {
    let place = Whole(size: size, isColoured: isColoured)
    if let known = whole[place] { return known }
    // A red-black tree's top is black, and one `height` black nodes deep has as many nodes.
    let forms: [TreeForm?] =
      isColoured
      ? (0...size).map { height in TreeForm(height: height, mayBeRed: false) } : [nil]
    let far = Int32(size)
    let all = forms.flatMap { form in
      part(Place(low: -far, high: far, size: size, form: form))
    }
    whole[place] = all
    return all
  }

  private func part(_ asked: Place) -> [KeyedTree] {
    let far = Int32(asked.size)
    let place = Place(
      low: max(asked.low, -far), high: min(asked.high, far), size: asked.size, form: asked.form)
    if let known = parts[place] { return known }
    var trees: [KeyedTree] = []
    if place.size > 0 {
      for top in tops(place.form) { add(to: &trees, place, top) }
    } else if (place.form?.height ?? 0) == 0 {
      trees = [.empty]
    }
    parts[place] = trees
    return trees
  }

  /// Adds the trees at `place` with the top `top`.
  private func add(to trees: inout [KeyedTree], _ place: Place, _ top: Top) {
    guard place.low <= place.high else { return }
    for key in place.low...place.high where NumberOrder.rank(of: key) < place.size {
      let left = place.size - 1 - NumberOrder.rank(of: key)
      for value in 0...(zeroes ? 0 : left) {
        let entry = KeyedEntry(key, NumberOrder.number(at: value))
        for onLeft in 0...(left - value) {
          let lefts = part(Place(low: place.low, high: key - 1, size: onLeft, form: top.below))
          let rest = left - value - onLeft
          let rights = part(Place(low: key + 1, high: place.high, size: rest, form: top.below))
          for one in lefts {
            for other in rights { trees.append(.coloured(top.colour, one, entry, other)) }
          }
        }
      }
    }
  }

  private func tops(_ form: TreeForm?) -> [Top] {
    guard let form else { return [Top(colour: nil, below: nil)] }
    let red = Top(colour: .red, below: TreeForm(height: form.height, mayBeRed: false))
    let black = Top(colour: .black, below: TreeForm(height: form.height - 1, mayBeRed: true))
    return (form.mayBeRed ? [red] : []) + (form.height > 0 ? [black] : [])
  }

  /// Hands `see` every valid input of size `size` that `property` may be given.
  func each(
    of property: TreeProperty, _ isColoured: Bool, _ size: Int, _ see: (TreeInput) -> Void
  ) {
    var input = TreeInput()
    fill(&input, (property, isColoured), size, see)
  }

  private func fill(
    _ input: inout TreeInput, _ of: (property: TreeProperty, isColoured: Bool), _ size: Int,
    _ see: (TreeInput) -> Void
  ) {
    let treesLeft = of.property.trees - input.trees.count
    let left = treesLeft + of.property.numbers - input.numbers.count
    if left == 0 { return see(input) }
    for part in (left == 1 ? size : 0)...size {
      if treesLeft == 0 {
        input.numbers.append(NumberOrder.number(at: part))
        fill(&input, of, size - part, see)
        input.numbers.removeLast()
        continue
      }
      for tree in trees(part, of.isColoured) {
        input.trees.append(tree)
        fill(&input, of, size - part, see)
        input.trees.removeLast()
      }
    }
  }
}
