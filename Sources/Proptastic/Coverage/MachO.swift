import Foundation

/// A 64-bit Mach-O file's functions: `LC_SYMTAB`'s symbols defined in a section, each ending where
/// the next starts, or where its section ends, as Mach-O symbols have no size.
enum MachO {
  /// The bytes a 64-bit little-endian Mach-O file starts with.
  static let magic: [UInt8] = [0xcf, 0xfa, 0xed, 0xfe]

  /// The header's length.
  static let headerLength: UInt64 = 32

  /// The load commands this reads: a 64-bit segment, with its sections, and the symbol table.
  static let segment: UInt64 = 0x19
  static let symbolTable: UInt64 = 0x2

  /// Where a segment's sections start in its command, and each one's length.
  static let sectionsStart: UInt64 = 72
  static let sectionLength: UInt64 = 80

  /// A symbol's length; in its `n_type`, the bits of a debugging entry, and those of a symbol
  /// defined in a section.
  static let symbolLength: UInt64 = 16
  static let debugging: UInt64 = 0xe0
  static let inSection: UInt64 = 0x0e

  /// Where `LC_SYMTAB` says the symbols and their names are.
  struct Table {
    /// Where the symbols start, and how many there are.
    let symbols: UInt64
    let count: UInt64
    /// Where their names start, and how many bytes they take.
    let names: UInt64
    let size: UInt64
  }

  /// A symbol defined in a section: where it starts, its section's number, from 1, and its name.
  struct Defined {
    /// Its address.
    let start: UInt64
    /// Its section's number, from 1.
    let section: UInt64
    /// Its name, without Mach-O's `_`.
    let name: String
  }

  /// The functions in `bytes`' symbol table; nil when it isn't a 64-bit Mach-O file with one.
  static func functions(in bytes: Image) -> [Function]? {
    guard bytes.starts(with: magic), let count = bytes.number(at: 16, width: 4),
      case (let ends, let table)? = commands(in: bytes, count: count),
      bytes.holds(table.count &* symbolLength, at: table.symbols)
    else { return nil }
    let defined = (0..<table.count).compactMap { index in
      self.defined(in: bytes, at: table.symbols &+ index &* symbolLength, table: table)
    }
    return ended(defined.sorted(using: KeyPathComparator(\.start)), sectionEnds: ends)
  }

  /// The sections' ends, by their numbers less 1, and the symbol table, from the `count` load
  /// commands, each at least the 8 bytes of its kind and size; nil when one runs past the bytes,
  /// or there's no symbol table.
  static func commands(in bytes: Image, count: UInt64) -> ([UInt64], Table)? {
    var ends: [UInt64] = []
    var table: Table?
    var offset = headerLength
    for _ in 0..<count {
      guard let kind = bytes.number(at: offset, width: 4),
        let size = bytes.number(at: offset &+ 4, width: 4)
      else { return nil }
      if kind == segment {
        guard let more = sectionEnds(in: bytes, segment: offset) else { return nil }
        ends += more
      }
      if kind == symbolTable { table = symbols(in: bytes, command: offset) }
      offset &+= max(size, 8)
    }
    return table.map { (ends, $0) }
  }

  /// Where each section of the segment whose command is at `offset` ends; nil when the bytes end
  /// before its sections do.
  static func sectionEnds(in bytes: Image, segment offset: UInt64) -> [UInt64]? {
    guard let count = bytes.number(at: offset &+ 64, width: 4) else { return nil }
    let ends = (0..<count).compactMap { index -> UInt64? in
      let section = offset &+ sectionsStart &+ index &* sectionLength
      guard let start = bytes.number(at: section &+ 32, width: 8),
        let size = bytes.number(at: section &+ 40, width: 8)
      else { return nil }
      return start &+ size
    }
    return UInt64(ends.count) == count ? ends : nil
  }

  /// Where the `LC_SYMTAB` at `offset` says the symbols are; nil when it's cut short.
  static func symbols(in bytes: Image, command offset: UInt64) -> Table? {
    guard let symbols = bytes.number(at: offset &+ 8, width: 4),
      let count = bytes.number(at: offset &+ 12, width: 4),
      let names = bytes.number(at: offset &+ 16, width: 4),
      let size = bytes.number(at: offset &+ 20, width: 4)
    else { return nil }
    return Table(symbols: symbols, count: count, names: names, size: size)
  }

  /// The symbol at `offset`, when it's defined in a section and not a debugging entry; nil when it
  /// isn't, or its name isn't in the table's names.
  static func defined(in bytes: Image, at offset: UInt64, table: Table) -> Defined? {
    guard let kind = bytes.number(at: offset &+ 4, width: 1),
      kind & debugging == 0, kind & inSection == inSection,
      let section = bytes.number(at: offset &+ 5, width: 1),
      let name = bytes.number(at: offset, width: 4),
      let start = bytes.number(at: offset &+ 8, width: 8),
      let said = bytes.name(at: name, table: table.names, end: table.names &+ table.size)
    else { return nil }
    let bare = said.hasPrefix("_") ? String(said.dropFirst()) : said
    return Defined(start: start, section: section, name: bare)
  }

  /// Each of `defined`, sorted by where they start, ending where the next starts or its section
  /// ends, whichever is first.
  static func ended(_ defined: [Defined], sectionEnds ends: [UInt64]) -> [Function] {
    defined.indices.map { index in
      let symbol = defined[index]
      let sectionEnd = symbol.section > 0 ? ends.dropFirst(Int(symbol.section) - 1).first : nil
      let next = index + 1 < defined.count ? defined[index + 1].start : UInt64.max
      return Function(
        start: symbol.start, end: min(sectionEnd ?? symbol.start, next), name: symbol.name)
    }
  }
}
