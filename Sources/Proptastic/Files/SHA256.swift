/// SHA-256 (FIPS 180-4), for the names and ids the files are kept under: a counterexample's id
/// (decision 52), the name of a file or folder named after a property (decision 90), and a corpus
/// entry's name (`counterexamples.corpusNames`). Written here because Foundation on Linux has no
/// hash, and one function is no reason for a dependency; the contract's golden ids and names, and
/// FIPS's own examples, hold it to the standard in the tests.
enum SHA256 {
  /// The first `count` lower-case hex digits, an even number of them, of the SHA-256 of `text`'s
  /// UTF-8 bytes.
  static func hex(_ text: String, digits count: Int) -> String {
    let bytes = digest(Array(text.utf8)).prefix(count / 2)
    let hex = bytes.map { byte in
      let digits = String(byte, radix: 16)
      return byte < 0x10 ? "0" + digits : digits
    }
    return hex.joined()
  }

  /// The 32 bytes of the SHA-256 of `message`.
  static func digest(_ message: [UInt8]) -> [UInt8] {
    var state = initial
    let padded = Self.padded(message)
    for start in stride(from: 0, to: padded.count, by: 64) {
      compress(&state, padded[start..<start + 64])
    }
    return state.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> (24 - 8 * $0)) }
    }
  }

  /// `message`, a 1 bit, 0 bits up to 56 bytes past a multiple of 64, and its length in bits as
  /// 8 big-endian bytes.
  static func padded(_ message: [UInt8]) -> [UInt8] {
    var padded = message + [0x80]
    padded += [UInt8](repeating: 0, count: (64 + 56 - padded.count % 64) % 64)
    let bits = UInt64(message.count) &* 8
    padded += (0..<8).map { UInt8(truncatingIfNeeded: bits >> (56 - 8 * UInt64($0))) }
    return padded
  }

  /// One 64-byte block folded into `state`.
  private static func compress(_ state: inout [UInt32], _ block: ArraySlice<UInt8>) {
    let schedule = Self.schedule(block)
    // FIPS's a to h, in two halves: a round moves each along one, without an array for each round.
    var (upper, lower) = (SIMD4(state[0..<4]), SIMD4(state[4..<8]))
    for round in 0..<64 {
      let chosen = (lower.x & lower.y) ^ (~lower.x & lower.z)
      let first =
        lower.w &+ sigma(lower.x, 6, 11, 25) &+ chosen &+ rounds[round] &+ schedule[round]
      let majority = (upper.x & upper.y) ^ (upper.x & upper.z) ^ (upper.y & upper.z)
      let second = sigma(upper.x, 2, 13, 22) &+ majority
      lower = SIMD4(upper.w &+ first, lower.x, lower.y, lower.z)
      upper = SIMD4(first &+ second, upper.x, upper.y, upper.z)
    }
    for place in 0..<4 {
      state[place] &+= upper[place]
      state[place + 4] &+= lower[place]
    }
  }

  /// The 64 words a block's rounds take: its own 16, then each made from four before it.
  private static func schedule(_ block: ArraySlice<UInt8>) -> [UInt32] {
    var words = stride(from: block.startIndex, to: block.endIndex, by: 4).map { at in
      block[at..<at + 4].reduce(UInt32(0)) { word, byte in word << 8 | UInt32(byte) }
    }
    for index in 16..<64 {
      let early = words[index - 15]
      let late = words[index - 2]
      let low = rotated(early, 7) ^ rotated(early, 18) ^ (early >> 3)
      let high = rotated(late, 17) ^ rotated(late, 19) ^ (late >> 10)
      words.append(words[index - 16] &+ low &+ words[index - 7] &+ high)
    }
    return words
  }

  /// The three rotations of `word` added bit by bit: FIPS's Σ.
  private static func sigma(_ word: UInt32, _ one: UInt32, _ two: UInt32, _ three: UInt32)
    -> UInt32
  {
    rotated(word, one) ^ rotated(word, two) ^ rotated(word, three)
  }

  /// `word` rotated right by `places`.
  private static func rotated(_ word: UInt32, _ places: UInt32) -> UInt32 {
    word >> places | word << (32 - places)
  }

  /// The hash's first words: the fractional parts of the square roots of the first 8 primes.
  private static let initial: [UInt32] = [
    0x6a09_e667, 0xbb67_ae85, 0x3c6e_f372, 0xa54f_f53a, 0x510e_527f, 0x9b05_688c, 0x1f83_d9ab,
    0x5be0_cd19,
  ]

  /// Each round's constant: the fractional parts of the cube roots of the first 64 primes.
  private static let rounds: [UInt32] = [
    0x428a_2f98, 0x7137_4491, 0xb5c0_fbcf, 0xe9b5_dba5, 0x3956_c25b, 0x59f1_11f1, 0x923f_82a4,
    0xab1c_5ed5, 0xd807_aa98, 0x1283_5b01, 0x2431_85be, 0x550c_7dc3, 0x72be_5d74, 0x80de_b1fe,
    0x9bdc_06a7, 0xc19b_f174, 0xe49b_69c1, 0xefbe_4786, 0x0fc1_9dc6, 0x240c_a1cc, 0x2de9_2c6f,
    0x4a74_84aa, 0x5cb0_a9dc, 0x76f9_88da, 0x983e_5152, 0xa831_c66d, 0xb003_27c8, 0xbf59_7fc7,
    0xc6e0_0bf3, 0xd5a7_9147, 0x06ca_6351, 0x1429_2967, 0x27b7_0a85, 0x2e1b_2138, 0x4d2c_6dfc,
    0x5338_0d13, 0x650a_7354, 0x766a_0abb, 0x81c2_c92e, 0x9272_2c85, 0xa2bf_e8a1, 0xa81a_664b,
    0xc24b_8b70, 0xc76c_51a3, 0xd192_e819, 0xd699_0624, 0xf40e_3585, 0x106a_a070, 0x19a4_c116,
    0x1e37_6c08, 0x2748_774c, 0x34b0_bcb5, 0x391c_0cb3, 0x4ed8_aa4a, 0x5b9c_ca4f, 0x682e_6ff3,
    0x748f_82ee, 0x78a5_636f, 0x84c8_7814, 0x8cc7_0208, 0x90be_fffa, 0xa450_6ceb, 0xbef9_a3f7,
    0xc671_78f2,
  ]
}
