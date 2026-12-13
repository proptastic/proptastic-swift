/// The seed of a property's random stream: the run's seed and the test's name mixed, so seeds a
/// few apart draw unrelated streams, and two tests of one name draw the same (decision 12). The
/// name is `Test.current.name`, the function with its argument labels, `sortKeepsSize()`, or under
/// XCTest the method, `testSortKeepsSize`, never its suite or class, so mutastic's renamed copies
/// of a test draw what the original drew. Rust's formula.
func streamSeed(_ seed: Seed, name: String) -> UInt64 {
  mixed(mixed(seed.value ^ streamKey) &+ fnv1a(name))
}

/// Set apart from the seed itself, so a stream's first draws aren't the seed's own: Rust's and
/// Java's constant.
let streamKey: UInt64 = 0x012E_7177

/// FNV-1a, 64 bits, over the text's UTF-8: a name's hash that's the same on every platform and
/// toolchain, as Swift's own `Hasher` is not.
func fnv1a(_ text: String) -> UInt64 {
  text.utf8.reduce(0xCBF2_9CE4_8422_2325) { hash, byte in
    (hash ^ UInt64(byte)) &* 0x0100_0000_01B3
  }
}
