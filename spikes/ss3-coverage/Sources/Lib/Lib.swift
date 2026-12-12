/// Branches to reach, and a 32-bit magic number a fuzzer can't guess without seeing compares.
public func parse(_ bytes: [UInt8]) -> String {
  guard bytes.count >= 4 else { return "short" }
  let magic = UInt32(bytes[0]) << 24 | UInt32(bytes[1]) << 16 | UInt32(bytes[2]) << 8 | UInt32(bytes[3])
  if magic == 0xCAFE_BABE {
    if bytes.count > 6 { return "class, long" }
    return "class"
  }
  if bytes[0] > 200 { return "high" }
  return "other"
}

/// Work to time: the same loop, instrumented or not.
public func busy(_ n: Int) -> Int {
  var total = 0
  for index in 0..<n { total &+= index % 7 == 0 ? index : (index & 3) }
  return total
}
