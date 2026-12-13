import Foundation

/// A function in a binary: where it starts, where it ends, past its last byte, and its name as
/// the symbol table has it, mangled.
struct Function: Equatable, Sendable {
  /// Its first byte's address, as the symbol table says.
  let start: UInt64
  /// The address past its last byte.
  let end: UInt64
  /// Its name, mangled, without the `_` Mach-O puts before every name.
  let name: String
}

/// A binary's functions, read from its symbol table, so a probe's address can be told the function
/// that holds it, and so the Swift module it's in (decision 165, E22).
///
/// Read by hand from the two formats a test binary built on Linux or macOS has: a 64-bit
/// little-endian ELF file's `.symtab`, and a 64-bit Mach-O file's `LC_SYMTAB`. Anything else has
/// none that can be read, and every probe counts.
struct Symbols: Sendable {
  /// The functions, by where they start.
  let functions: [Function]

  /// `functions`, sorted by where they start.
  init(_ functions: [Function]) {
    self.functions = functions.sorted(using: KeyPathComparator(\.start))
  }

  /// The functions of a binary's bytes; nil when it isn't a 64-bit little-endian ELF or Mach-O
  /// file with a symbol table.
  init?(reading bytes: Image) {
    guard let functions = ELF.functions(in: bytes) ?? MachO.functions(in: bytes) else {
      return nil
    }
    self.init(functions)
  }

  /// The functions of the binary at `path`; nil when it can't be read, or as `init(reading:)`.
  init?(path: String) {
    guard let data = FileManager.default.contents(atPath: path) else { return nil }
    self.init(reading: Image(data))
  }

  /// Where the function `name` starts; nil when there's none of that name.
  func address(of name: String) -> UInt64? {
    functions.first { $0.name == name }?.start
  }

  /// Which of the functions holds `address`; nil when none does.
  func index(holding address: UInt64) -> Int? {
    var low = 0
    var high = functions.count
    while low < high {
      let middle = (low + high) / 2
      if functions[middle].start <= address { low = middle + 1 } else { high = middle }
    }
    guard low > 0, address < functions[low - 1].end else { return nil }
    return low - 1
  }
}

/// A binary's bytes, its image, read as little-endian numbers and names, each read checked
/// against its end.
struct Image: Sendable {
  /// The bytes, from 0.
  private let data: [UInt8]

  /// `data`'s bytes.
  init(_ data: some Sequence<UInt8>) {
    self.data = Array(data)
  }

  /// Whether the bytes start with `expected`.
  func starts(with expected: [UInt8]) -> Bool {
    data.starts(with: expected)
  }

  /// Whether `length` bytes from `offset` are all there.
  func holds(_ length: UInt64, at offset: UInt64) -> Bool {
    offset <= UInt64(data.count) && length <= UInt64(data.count) - offset
  }

  /// The little-endian number `width` bytes wide at `offset`; nil when the bytes end before it.
  func number(at offset: UInt64, width: Int) -> UInt64? {
    guard let start = Int(exactly: offset), start <= data.count - width else { return nil }
    return data[start..<start + width].reversed().reduce(0) { $0 << 8 | UInt64($1) }
  }

  /// The name at `offset` in the table of names from `table` up to `end`: its bytes up to the
  /// first 0; nil when there's no 0 before the table ends, or they aren't UTF-8.
  func name(at offset: UInt64, table: UInt64, end: UInt64) -> String? {
    let bound = min(end, UInt64(data.count))
    let start = table.addingReportingOverflow(offset)
    guard !start.overflow else { return nil }
    let rest = data[Int(min(start.partialValue, bound))..<Int(bound)]
    guard let zero = rest.firstIndex(of: 0) else { return nil }
    return String(validating: rest[..<zero], as: UTF8.self)
  }
}
