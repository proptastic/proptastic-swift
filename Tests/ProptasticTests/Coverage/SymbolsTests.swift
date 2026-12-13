import Testing

@testable import Proptastic

@Suite struct SymbolsTests {
  /// An ELF file with two functions, and symbols that aren't functions defined in it.
  func elf() -> ELFFile {
    var file = ELFFile()
    let parse = file.names.add("$s6Reader5parseyyF")
    let anchor = file.names.add("__sanitizer_cov_pcs_init")
    let data = file.names.add("$s6Reader4dataSivp")
    file.symbols = [
      .init(name: parse, start: 0x2000, size: 0x40),
      .init(name: data, info: 0x11, start: 0x3000, size: 8),
      .init(name: anchor, info: 0x02, start: 0x1000, size: 0x10),
      .init(name: anchor, section: 0, start: 0, size: 0),
      .init(name: 0x1000, start: 0x4000, size: 4),
    ]
    return file
  }

  @Test func anELFFilesFunctionsAreItsSymbolTablesFunctions() throws {
    let symbols = try #require(Symbols(reading: Image(elf().bytes)))
    #expect(
      symbols.functions == [
        Function(start: 0x1000, end: 0x1010, name: "__sanitizer_cov_pcs_init"),
        Function(start: 0x2000, end: 0x2040, name: "$s6Reader5parseyyF"),
      ])
  }

  @Test func anELFFileItCantReadHasNone() {
    var other = elf()
    other.classAndData = [1, 1]
    #expect(ELF.functions(in: Image(other.bytes)) == nil)
    other.classAndData = [2, 2]
    #expect(ELF.functions(in: Image(other.bytes)) == nil)
    var short = elf()
    short.sectionCount = 1000
    #expect(ELF.functions(in: Image(short.bytes)) == nil)
    var none = elf()
    none.symbolKind = 11
    #expect(ELF.functions(in: Image(none.bytes)) == nil)
    var unlinked = elf()
    unlinked.link = 3
    #expect(ELF.functions(in: Image(unlinked.bytes)) == nil)
    var overrun = elf()
    overrun.overrun = 24 + UInt64(overrun.names.bytes.count)
    #expect(ELF.functions(in: Image(overrun.bytes)) == nil)
    #expect(ELF.functions(in: Image(elf().bytes.prefix(0x3d))) == nil)
  }

  @Test func anELFFileAsLongAsItsTablesIsRead() throws {
    var exact = elf()
    exact.overrun = UInt64(exact.names.bytes.count)
    #expect(try #require(ELF.functions(in: Image(exact.bytes))).count == 2)
    #expect(ELF.functions(in: Image(elf().bytes))?.count == 2)
  }

  /// A Mach-O file with functions in two sections, and symbols that aren't functions defined in
  /// one, out of order.
  func machO() -> MachOFile {
    var file = MachOFile()
    file.sections = [(0x100, 0x100), (0x300, 0x80)]
    let first = file.names.add("_first")
    let second = file.names.add("_second")
    let third = file.names.add("third")
    let other = file.names.add("_other")
    file.symbols = [
      .init(name: third, section: 2, start: 0x300),
      .init(name: second, start: 0x180),
      .init(name: first, start: 0x100),
      .init(name: other, kind: 0x2e, start: 0x110),
      .init(name: other, kind: 0x01, start: 0x120),
      .init(name: other, kind: 0x0e, section: 0, start: 0x400),
      .init(name: other, kind: 0x0e, section: 3, start: 0x500),
      .init(name: 0x1000, start: 0x130),
    ]
    file.others = [(0x1b, 24), (0x1c, 8)]
    return file
  }

  @Test func aMachOFilesFunctionsEndWhereTheNextStartsOrTheirSectionEnds() throws {
    let symbols = try #require(Symbols(reading: Image(machO().bytes)))
    #expect(
      symbols.functions == [
        Function(start: 0x100, end: 0x180, name: "first"),
        Function(start: 0x180, end: 0x200, name: "second"),
        Function(start: 0x300, end: 0x380, name: "third"),
        Function(start: 0x400, end: 0x400, name: "other"),
        Function(start: 0x500, end: 0x500, name: "other"),
      ])
  }

  @Test func aMachOFileItCantReadHasNone() {
    var untabled = machO()
    untabled.hasTable = false
    #expect(MachO.functions(in: Image(untabled.bytes)) == nil)
    var overcounted = machO()
    overcounted.overcount = 64
    #expect(MachO.functions(in: Image(overcounted.bytes)) == nil)
    var other = machO().bytes
    other[0] = 0xce
    #expect(MachO.functions(in: Image(other)) == nil)
    var many = machO()
    many.extraSections = 1000
    #expect(MachO.functions(in: Image(many.bytes)) == nil)
    #expect(MachO.functions(in: Image(machO().bytes.prefix(32 + 4))) == nil)
    #expect(MachO.functions(in: Image(machO().bytes.prefix(32 + 72 + 160 + 32 + 20))) == nil)
    #expect(MachO.functions(in: Image(elf().bytes)) == nil)
  }

  @Test func aCommandShorterThanItsHeaderIsReadAsItsHeader() throws {
    var tiny = machO()
    tiny.others = [(0x1b, 0), (0x1c, 7), (0x1d, 8)]
    #expect(try #require(MachO.functions(in: Image(tiny.bytes))).count == 5)
  }

  @Test func aSegmentsSectionsMustAllBeThere() {
    var file = MachOFile()
    file.sections = [(0x100, 0x100), (0x300, 0x80)]
    let bytes = file.bytes
    #expect(MachO.sectionEnds(in: Image(bytes), segment: 32) == [0x200, 0x380])
    #expect(MachO.sectionEnds(in: Image(bytes.prefix(32 + 72 + 80 + 48)), segment: 32) != nil)
    #expect(MachO.sectionEnds(in: Image(bytes.prefix(32 + 72 + 80 + 47)), segment: 32) == nil)
    #expect(MachO.sectionEnds(in: Image(bytes.prefix(32 + 67)), segment: 32) == nil)
  }

  @Test func aSymbolTableCutShortIsNone() {
    let image = Image(Array(repeating: 1, count: 24))
    #expect(MachO.symbols(in: image, command: 0)?.size == 0x0101_0101)
    #expect(MachO.symbols(in: image, command: 1) == nil)
  }

  @Test func anythingElseHasNoSymbols() {
    #expect(Symbols(reading: Image([1, 2, 3, 4])) == nil)
    #expect(Symbols(reading: Image([])) == nil)
    #expect(Symbols(path: "") == nil)
    #expect(Symbols(path: "/proptastic/none") == nil)
  }

  @Test func theTestBinaryHasTheProbesCallbacks() throws {
    let path = try #require(SanitizerCoverage.imagePath())
    let symbols = try #require(Symbols(path: path))
    #expect(symbols.address(of: Attribution.anchor) != nil)
    #expect(symbols.functions.count > 1000)
  }

  @Test func aFunctionHoldsTheAddressesFromItsStartToItsEnd() {
    let symbols = Symbols([
      Function(start: 0x300, end: 0x300, name: "empty"),
      Function(start: 0x200, end: 0x240, name: "second"),
      Function(start: 0x100, end: 0x180, name: "first"),
    ])
    #expect(symbols.functions.map(\.name) == ["first", "second", "empty"])
    let held = [0xff, 0x100, 0x17f, 0x180, 0x200, 0x23f, 0x240, 0x300, 0x301].map {
      symbols.index(holding: $0)
    }
    #expect(held == [nil, 0, 0, nil, 1, 1, nil, nil, nil])
    #expect(symbols.address(of: "second") == 0x200)
    #expect(symbols.address(of: "third") == nil)
    #expect(Symbols([]).index(holding: 0) == nil)
  }

  @Test func anImageReadsLittleEndianNumbersWithinItsBytes() {
    let image = Image([1, 2, 3, 4, 5, 6, 7, 8, 9])
    #expect(image.number(at: 0, width: 2) == 0x0201)
    #expect(image.number(at: 1, width: 8) == 0x0908_0706_0504_0302)
    #expect(image.number(at: 2, width: 8) == nil)
    #expect(image.number(at: 8, width: 1) == 9)
    #expect(image.number(at: 9, width: 1) == nil)
    #expect(image.number(at: .max, width: 1) == nil)
    #expect(image.starts(with: [1, 2]) && !image.starts(with: [2]))
  }

  @Test func anImageSaysWhetherItHoldsBytes() {
    let image = Image([1, 2, 3, 4])
    #expect(image.holds(4, at: 0) && image.holds(0, at: 4) && image.holds(1, at: 3))
    #expect(!image.holds(5, at: 0) && !image.holds(1, at: 4) && !image.holds(0, at: 5))
    #expect(!image.holds(.max, at: 1))
  }

  @Test func anImageReadsANameUpToItsZeroWithinItsTable() {
    let image = Image(Array("xab\u{0}cd\u{0}ef".utf8))
    #expect(image.name(at: 0, table: 1, end: 9) == "ab")
    #expect(image.name(at: 3, table: 1, end: 9) == "cd")
    #expect(image.name(at: 2, table: 1, end: 9) == "")
    #expect(image.name(at: 6, table: 1, end: 9) == nil)
    #expect(image.name(at: 3, table: 1, end: 6) == nil)
    #expect(image.name(at: 3, table: 1, end: 7) == "cd")
    #expect(image.name(at: 3, table: 1, end: 100) == "cd")
    #expect(image.name(at: 0, table: 9, end: 100) == nil)
    #expect(image.name(at: 0, table: 4, end: 4) == nil)
    #expect(image.name(at: .max, table: 1, end: 9) == nil)
    #expect(Image([0x61, 0xff, 0]).name(at: 0, table: 0, end: 3) == nil)
    #expect(image.name(at: 0, table: 10, end: 100) == nil)
    #expect(image.name(at: 1, table: 5, end: 3) == nil)
    #expect(image.name(at: 0, table: 5, end: 7) == "d")
    #expect(image.name(at: 0, table: 5, end: 6) == nil)
  }
}
