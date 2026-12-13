/// A 64-bit little-endian ELF file's functions: its `.symtab`'s `STT_FUNC` entries, with the
/// string table the section links to.
enum ELF {
  /// The bytes an ELF file starts with, then its class, 64-bit, and its data, little-endian.
  static let magic: [UInt8] = [0x7f, 0x45, 0x4c, 0x46, 2, 1]

  /// A section header's length, and `sh_type` of the full symbol table.
  static let sectionLength: UInt64 = 64
  static let symbolTable: UInt64 = 2

  /// A symbol's length, and its type in `st_info`'s low four bits for a function.
  static let symbolLength: UInt64 = 24
  static let function: UInt64 = 2

  /// A section header's fields this reads.
  struct Section {
    /// `sh_type`.
    let kind: UInt64
    /// Where its bytes start in the file, and how many there are.
    let offset: UInt64
    let size: UInt64
    /// The section it links to: a symbol table's names.
    let link: UInt64
  }

  /// The functions in `bytes`' `.symtab`; nil when it isn't a 64-bit little-endian ELF file or
  /// has no symbol table.
  static func functions(in bytes: Image) -> [Function]? {
    guard bytes.starts(with: magic), let sections = sections(of: bytes),
      let symbols = sections.first(where: { $0.kind == symbolTable }),
      let names = sections.dropFirst(Int(symbols.link)).first,
      bytes.holds(symbols.size, at: symbols.offset)
    else { return nil }
    return (0..<symbols.size / symbolLength).compactMap { index in
      function(in: bytes, at: symbols.offset &+ index &* symbolLength, names: names)
    }
  }

  /// The section headers, from where the file's header says they are; nil when they aren't all
  /// there.
  static func sections(of bytes: Image) -> [Section]? {
    guard let table = bytes.number(at: 0x28, width: 8),
      let count = bytes.number(at: 0x3c, width: 2)
    else { return nil }
    let sections = (0..<count).compactMap { index in
      section(in: bytes, at: table &+ index * sectionLength)
    }
    return UInt64(sections.count) == count ? sections : nil
  }

  /// The section header at `offset`; nil when the bytes end before it does.
  static func section(in bytes: Image, at offset: UInt64) -> Section? {
    guard let kind = bytes.number(at: offset &+ 4, width: 4),
      let start = bytes.number(at: offset &+ 0x18, width: 8),
      let size = bytes.number(at: offset &+ 0x20, width: 8),
      let link = bytes.number(at: offset &+ 0x28, width: 4)
    else { return nil }
    return Section(kind: kind, offset: start, size: size, link: link)
  }

  /// The function the symbol at `offset` is, named from `names`; nil when it's another kind of
  /// symbol, is undefined here, or it or its name isn't in the bytes.
  static func function(in bytes: Image, at offset: UInt64, names: Section) -> Function? {
    guard let info = bytes.number(at: offset &+ 4, width: 1), info & 0xf == function,
      let section = bytes.number(at: offset &+ 6, width: 2), section != 0,
      let name = bytes.number(at: offset, width: 4),
      let start = bytes.number(at: offset &+ 8, width: 8),
      let size = bytes.number(at: offset &+ 16, width: 8),
      let said = bytes.name(at: name, table: names.offset, end: names.offset &+ names.size)
    else { return nil }
    return Function(start: start, end: start &+ size, name: said)
  }
}
