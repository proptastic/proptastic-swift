/// Which counters count (decision 165, E22): each counter's entry in the PC table is told the
/// function that holds it, from the binary's symbol table, and the function its module, from its
/// mangled name, so only the modules covered count, never proptastic's own. Where the symbols
/// can't be read, every counter counts, and a count says it's the test binary's.
///
/// A counter whose entry the linker dropped counts nowhere: its address points at nothing, and no
/// input can reach it.
struct Attribution: Sendable {
  /// The function every instrumented binary has, as it links the probes' callbacks: where it is in
  /// the process, less where the symbol table says, is how far the binary was moved as it loaded.
  static let anchor = "__sanitizer_cov_pcs_init"

  /// Addresses below this are in the first page, where no code is ever loaded.
  static let firstPage: UInt64 = 4096

  /// The functions of the binary, whether each counts, and how far the binary was moved.
  struct Holders: Sendable {
    /// The binary's functions.
    let symbols: Symbols
    /// Whether each of them counts.
    let counts: [Bool]
    /// How far the binary was moved as it loaded.
    let bias: UInt64

    /// Whether the code at `address` in the process counts: it's in a function that does.
    func counts(_ address: UInt64) -> Bool {
      symbols.index(holding: address &- bias).map { counts[$0] } ?? false
    }
  }

  /// The functions that hold the counters; nil when the binary's symbols couldn't be read.
  let holders: Holders?

  /// For each counter, whether it counts.
  let counted: [Bool]

  /// The counters that count, by their places.
  let places: [Int]

  /// For the counters of the PC table `pcs`, the addresses of their blocks, in a binary whose
  /// functions are `symbols` and whose anchor is at `anchor` in the process: those of the
  /// functions in `modules` count.
  init(pcs: [UInt64], symbols: Symbols?, anchor: UInt64, covering modules: Set<String>) {
    let holders = symbols.flatMap { symbols in
      symbols.address(of: Self.anchor).map { start in
        Holders(
          symbols: symbols,
          counts: symbols.functions.map { Mangled.counts($0.name, covering: modules) },
          bias: anchor &- start)
      }
    }
    self.holders = holders
    let counted = pcs.map { $0 >= Self.firstPage && holders?.counts($0) != false }
    self.counted = counted
    places = counted.indices.filter { counted[$0] }
  }

  /// Whether the counters were told apart by module.
  var attributed: Bool { holders != nil }

  /// How many counters count: the branches loaded.
  var loaded: Int { counted.count(where: \.self) }

  /// The counts, one for each counter, of those that count, in order: those of the counters
  /// past the PC table's end, which no entry says anything of, count too. Gathered, a search
  /// reads only the covered code's few counters, never every counter in the binary.
  func gathered(_ counts: [UInt8]) -> [UInt8] {
    places.prefix { $0 < counts.count }.map { counts[$0] } + counts.dropFirst(counted.count)
  }

  /// Whether a comparison made by the code at `caller` counts: every one where the counters
  /// weren't told apart.
  func counts(caller: UInt64) -> Bool {
    holders?.counts(caller) != false
  }
}
