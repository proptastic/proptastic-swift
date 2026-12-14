extension TLA {
  /// Each of `to`'s variables that differs from `from`'s, by name, down to the value that does:
  /// `reserved 15 → 30`, `status[B] rejected → approved`. A function or a record with the same
  /// keys, and a sequence of the same length, are told apart key by key; anything else as a whole.
  static func differences(from: TLAState, to: TLAState) -> [String] {
    var out: [String] = []
    for name in to.keys.sorted() {
      if let value = to[name] { differ(&out, path: name, from: from[name], to: value) }
    }
    return out
  }

  /// Adds to `out` where `to`, at `path`, differs from `from`.
  private static func differ(_ out: inout [String], path: String, from: TLA?, to: TLA) {
    guard let from else {
      out.append("\(path) null → \(to.plainly)")
      return
    }
    guard !allows(from, to) else { return }
    switch (from, to) {
    case (.map(let before), .map(let after)) where before.map(\.key) == after.map(\.key):
      for (was, now) in zip(before, after) {
        differ(&out, path: "\(path)[\(was.key)]", from: was.value, to: now.value)
      }
    case (.seq(let before), .seq(let after)) where before.count == after.count:
      for (index, pair) in zip(before, after).enumerated() {
        differ(&out, path: "\(path)[\(index + 1)]", from: pair.0, to: pair.1)
      }
    default: out.append("\(path) \(from.plainly) → \(to.plainly)")
    }
  }
}
