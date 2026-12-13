/// Bytes written little-endian, for the binaries the symbol tables' tests build.
struct Written {
  /// What's written so far.
  var bytes: [UInt8] = []

  /// Writes `value`'s low `width` bytes, the lowest first.
  mutating func put(_ value: UInt64, width: Int) {
    for shift in 0..<width {
      bytes.append(UInt8(truncatingIfNeeded: value >> (8 * shift)))
    }
  }

  /// Writes zeros up to `length` bytes in all.
  mutating func pad(to length: Int) {
    bytes += Array(repeating: 0, count: max(0, length - bytes.count))
  }
}

/// A string table: each name's bytes and a 0, from a 0 at the start, as the formats write one.
struct NameTable {
  /// The table's bytes.
  private(set) var bytes: [UInt8] = [0]

  /// Adds `name`, and says where it starts.
  mutating func add(_ name: String) -> UInt64 {
    defer { bytes += Array(name.utf8) + [0] }
    return UInt64(bytes.count)
  }
}

/// A 64-bit little-endian ELF file with a symbol table, as small as it can be: its header, three
/// section headers (none, `.symtab` and `.strtab`), its symbols and their names.
struct ELFFile {
  /// One entry of the symbol table.
  struct Symbol {
    var name: UInt64
    var info: UInt64 = 0x12
    var section: UInt64 = 1
    var start: UInt64
    var size: UInt64
  }

  var symbols: [Symbol] = []
  var names = NameTable()
  /// The header's class and data bytes: 64-bit and little-endian.
  var classAndData: [UInt8] = [2, 1]
  /// How many section headers the header says there are.
  var sectionCount: UInt64 = 3
  /// The symbol table's type, and the section its names are in.
  var symbolKind: UInt64 = 2
  var link: UInt64 = 2
  /// How many bytes past the symbols the symbol table says it runs.
  var overrun: UInt64 = 0

  /// The file's bytes.
  var bytes: [UInt8] {
    let symbolsAt: UInt64 = 64 + 3 * 64
    let namesAt = symbolsAt + UInt64(symbols.count) * 24
    var file = Written(bytes: [0x7f, 0x45, 0x4c, 0x46] + classAndData)
    file.pad(to: 0x28)
    file.put(64, width: 8)
    file.pad(to: 0x3c)
    file.put(sectionCount, width: 2)
    file.pad(to: 128)
    file.bytes += section(kind: symbolKind, at: symbolsAt, size: namesAt - symbolsAt + overrun)
    file.bytes += section(kind: 3, at: namesAt, size: UInt64(names.bytes.count))
    for symbol in symbols { file.bytes += entry(symbol) }
    return file.bytes + names.bytes
  }

  /// A section header.
  func section(kind: UInt64, at offset: UInt64, size: UInt64) -> [UInt8] {
    var header = Written()
    header.put(0, width: 4)
    header.put(kind, width: 4)
    header.pad(to: 0x18)
    header.put(offset, width: 8)
    header.put(size, width: 8)
    header.put(link, width: 4)
    header.pad(to: 64)
    return header.bytes
  }

  /// A symbol table's entry.
  func entry(_ symbol: Symbol) -> [UInt8] {
    var entry = Written()
    entry.put(symbol.name, width: 4)
    entry.put(symbol.info, width: 1)
    entry.put(0, width: 1)
    entry.put(symbol.section, width: 2)
    entry.put(symbol.start, width: 8)
    entry.put(symbol.size, width: 8)
    return entry.bytes
  }
}

/// A 64-bit Mach-O file with a symbol table, as small as it can be: its header, its load
/// commands, its symbols and their names.
struct MachOFile {
  /// One entry of the symbol table.
  struct Symbol {
    var name: UInt64
    var kind: UInt64 = 0x0f
    var section: UInt64 = 1
    var start: UInt64
  }

  var symbols: [Symbol] = []
  var names = NameTable()
  /// Each section's start and size, all in one segment.
  var sections: [(start: UInt64, size: UInt64)] = []
  /// The load commands after the segment and the symbol table: a kind and a size each, padded to
  /// at least 8 bytes.
  var others: [(kind: UInt64, size: UInt64)] = []
  /// Whether there's a symbol table, and how many more symbols it says it has than it does.
  var hasTable = true
  var overcount: UInt64 = 0
  /// How many more sections the segment says it has than it holds.
  var extraSections: UInt64 = 0

  /// The file's bytes.
  var bytes: [UInt8] {
    let others = others.flatMap { command(kind: $0.kind, size: $0.size) }
    let segment = segment()
    let count = 1 + self.others.count + (hasTable ? 1 : 0)
    let symbolsAt = UInt64(32 + segment.count + (hasTable ? 24 : 0) + others.count)
    let namesAt = symbolsAt + UInt64(symbols.count) * 16
    let commands = segment + (hasTable ? table(at: symbolsAt, names: namesAt) : []) + others
    var file = Written(bytes: [0xcf, 0xfa, 0xed, 0xfe])
    file.pad(to: 16)
    file.put(UInt64(count), width: 4)
    file.put(UInt64(commands.count), width: 4)
    file.pad(to: 32)
    return file.bytes + commands + symbols.flatMap(entry) + names.bytes
  }

  /// The segment, with its sections.
  func segment() -> [UInt8] {
    var segment = Written()
    segment.put(0x19, width: 4)
    segment.put(72 + 80 * UInt64(sections.count), width: 4)
    segment.pad(to: 64)
    segment.put(UInt64(sections.count) + extraSections, width: 4)
    segment.pad(to: 72)
    for (start, size) in sections {
      let at = segment.bytes.count
      segment.pad(to: at + 32)
      segment.put(start, width: 8)
      segment.put(size, width: 8)
      segment.pad(to: at + 80)
    }
    return segment.bytes
  }

  /// A load command of `kind`, `size` bytes, of zeros after its header.
  func command(kind: UInt64, size: UInt64) -> [UInt8] {
    var command = Written()
    command.put(kind, width: 4)
    command.put(size, width: 4)
    command.pad(to: Int(max(size, 8)))
    return command.bytes
  }

  /// `LC_SYMTAB`.
  func table(at symbolsAt: UInt64, names namesAt: UInt64) -> [UInt8] {
    var table = Written()
    table.put(0x2, width: 4)
    table.put(24, width: 4)
    table.put(symbolsAt, width: 4)
    table.put(UInt64(symbols.count) + overcount, width: 4)
    table.put(namesAt, width: 4)
    table.put(UInt64(names.bytes.count), width: 4)
    return table.bytes
  }

  /// A symbol table's entry.
  func entry(_ symbol: Symbol) -> [UInt8] {
    var entry = Written()
    entry.put(symbol.name, width: 4)
    entry.put(symbol.kind, width: 1)
    entry.put(symbol.section, width: 1)
    entry.put(0, width: 2)
    entry.put(symbol.start, width: 8)
    return entry.bytes
  }
}
