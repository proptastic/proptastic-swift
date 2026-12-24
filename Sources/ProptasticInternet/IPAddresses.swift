import Proptastic

/// IP addresses, as their text: version 4 first, `192.168.0.1`, then version 6 as RFC 5952 writes
/// it, `2001:db8::1`, each address's parts drawn as numbers. Edges include the unspecified,
/// loopback and broadcast addresses, the private ranges, link-local, shared address space and
/// multicast, then version 6's unspecified, loopback, link-local, documentation and multicast forms
/// and an IPv4-mapped address, kept as version 6, `::ffff:127.0.0.1`. A counterexample shrinks
/// toward `0.0.0.0`. Text, as Swift has no IP address type on every platform.
/// Provisional: a minor release may change what's drawn.
///
/// ```swift
/// await forAll(ipAddresses()).check { address in
///   let isVersionSix = address.contains(":")
///   #expect(isVersionSix || address.split(separator: ".").count == 4)
/// }
/// ```
public func ipAddresses() -> IPAddresses {
  let versions = oneOf(domain(versionFour), domain(versionSix))
  return IPAddresses(
    addresses: versions.edges(
      "0.0.0.0", "127.0.0.1", "255.255.255.255", "10.0.0.1", "172.16.0.1", "192.168.0.1",
      "169.254.0.1", "100.64.0.1", "224.0.0.1", "::", "::1", "fe80::1", "2001:db8::1", "ff02::1",
      "::ffff:127.0.0.1"))
}

/// IP addresses, as their text: made by `ipAddresses()`.
public struct IPAddresses: Domain {
  /// Either version, with the edges.
  let addresses: Edges<OneOf<String>>

  /// A version, then its parts; or one of the edges.
  public func draw(_ source: Source) -> String {
    source.draw(addresses)
  }
}

/// A version 4 address: four parts, each a byte.
func versionFour(_ source: Source) -> String {
  let part = integers(UInt8.self).withoutWidths()
  return (0..<4).map { _ in String(source.draw(part)) }.joined(separator: ".")
}

/// A version 6 address: eight groups, each 16 bits, written as RFC 5952 writes them.
func versionSix(_ source: Source) -> String {
  let group = integers(UInt16.self).withoutWidths()
  return versionSixText((0..<8).map { _ in source.draw(group) })
}

/// The eight `groups` as RFC 5952 writes them: lower-case hex without leading zeros, the longest
/// run of two or more zero groups, the first of any as long, as `::`; and an IPv4-mapped address
/// with its last two groups as a version 4 address, `::ffff:127.0.0.1`.
func versionSixText(_ groups: [UInt16]) -> String {
  if groups.starts(with: [0, 0, 0, 0, 0, 0xffff]) {
    let bytes = groups[6...].flatMap { group in [group >> 8, group & 0xff] }
    return "::ffff:" + bytes.map(String.init).joined(separator: ".")
  }
  let hex = groups.map { group in String(group, radix: 16) }
  guard let run = longestZeros(groups) else { return hex.joined(separator: ":") }
  let before = hex[..<run.lowerBound].joined(separator: ":")
  let after = hex[run.upperBound...].joined(separator: ":")
  return before + "::" + after
}

/// Where the longest run of two or more zero groups is, the first of any as long; nil where there
/// is none.
func longestZeros(_ groups: [UInt16]) -> Range<Int>? {
  var longest: Range<Int>?
  var start: Int?
  for (at, group) in (groups + [1]).enumerated() {
    if group == 0 {
      start = start ?? at
    } else if let from = start {
      let run = from..<at
      if run.count > longest?.count ?? 1 {
        longest = run
      }
      start = nil
    }
  }
  return longest
}
