import ProptasticProbes

/// The process's coverage, as the compiler's sanitizer coverage counts it and `ProptasticProbes`'
/// callbacks keep it (E22): what a search reads when the tests were built with
/// `-Xfrontend -sanitize=fuzzer -Xfrontend
/// -sanitize-coverage=edge,inline-8bit-counters,pc-table,trace-cmp`. Built without, it has no
/// counters and keeps no comparisons, and costs nothing.
///
/// A counter is its index, valid for one build: the compiler numbers them in link order, so any
/// change to the code, the toolchain or the build renumbers them.
struct SanitizerCoverage: Probes {
  /// The most comparisons a take returns (decision 71).
  static let mostCompares = 64

  /// Which counters count.
  let attribution: Attribution

  /// The process's coverage, counting the modules named `modules`, the symbols read from the
  /// binary at `image`, the one the probes are in unless said: the PC table and the symbols are
  /// read once, here.
  init(covering modules: Set<String>, image: String? = imagePath()) {
    attribution = Attribution(
      pcs: Self.pcTable(), symbols: image.flatMap(Symbols.init(path:)),
      anchor: UInt64(proptastic_probes_anchor()), covering: modules)
  }

  var counters: Int { proptastic_probes_counters() }

  var loaded: Int { attribution.loaded }

  var attributed: Bool { attribution.attributed }

  func reset() {
    proptastic_probes_reset()
  }

  func snapshot(into counts: inout [UInt8]) {
    var all = Array(repeating: UInt8(0), count: counters)
    _ = proptastic_probes_snapshot(&all, all.count)
    counts = attribution.gathered(all)
  }

  func armCompares(_ armed: Bool) {
    proptastic_probes_arm_compares(armed)
  }

  func takeCompares() -> [Compare] {
    var made = Array(repeating: ProptasticCompare(), count: Int(PROPTASTIC_COMPARES))
    let taken = proptastic_probes_take_compares(&made, made.count)
    let counted = made.prefix(taken).lazy.filter { attribution.counts(caller: UInt64($0.caller)) }
    return counted.prefix(Self.mostCompares).map { made in
      Compare(width: Int(made.width), constant: made.constant, left: made.left, right: made.right)
    }
  }

  /// The address of each counter's block, from the PC table.
  static func pcTable() -> [UInt64] {
    var words = Array(repeating: UInt(0), count: 2 * proptastic_probes_pc_entries())
    let copied = proptastic_probes_pcs(&words, words.count)
    return stride(from: 0, to: copied, by: 2).map { UInt64(words[$0]) }
  }

  /// The path of the binary the probes' callbacks are in: empty when the system can't say, and
  /// nil when it isn't UTF-8.
  static func imagePath() -> String? {
    var path = Array(repeating: CChar(0), count: 4096)
    let length = proptastic_probes_image(&path, path.count)
    return String(validating: path.prefix(length).map { UInt8(bitPattern: $0) }, as: UTF8.self)
  }
}
