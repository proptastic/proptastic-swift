extension Search {
  /// An input as a search keeps and changes it (decision 69): its choices, and for each, how its
  /// domain turns a number into it, where an integer was drawn in that one choice, so a compared
  /// number goes in as the choice that draws it (decision 71).
  struct Input: Equatable {
    /// Its choices.
    private(set) var choices: [Choice]
    /// For each choice, the range an integer was drawn from in it, or nil.
    private(set) var encodings: [Whole?]

    /// The choices given, none with an encoding.
    init(_ choices: [Choice] = [], encodings: [Whole?]? = nil) {
      self.choices = choices
      self.encodings = encodings ?? Array(repeating: nil, count: choices.count)
    }

    /// What `source` drew, with how each integer it drew in one choice was encoded.
    init(drawn source: Source) {
      let choices = source.choices.choices
      self.init(
        choices, encodings: choices.indices.map { index in source.encodings[index] })
    }

    /// How many choices it has.
    var count: Int { choices.count }

    /// Whether it has none.
    var isEmpty: Bool { choices.isEmpty }

    /// Its choices as the files write them.
    var written: Choices { Choices(choices) }

    /// This input with the choice at `index` given `value`.
    func with(_ index: Int, value: UInt64) -> Input {
      var changed = self
      changed.choices[index].value = value
      return changed
    }

    /// The choices from `from` up to `to`, each with its encoding.
    func slice(_ from: Int, _ to: Int) -> Input {
      Input(Array(choices[from..<to]), encodings: Array(encodings[from..<to]))
    }

    /// `parts`, one after another.
    static func joined(_ parts: [Input]) -> Input {
      Input(parts.flatMap(\.choices), encodings: parts.flatMap(\.encodings))
    }
  }
}
