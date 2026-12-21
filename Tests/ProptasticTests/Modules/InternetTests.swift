import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticInternet

/// A host name as RFC 1123 has it: labels of letters, digits and hyphens.
private let hostPattern = "(\(labelPattern)\\.)+\(labelPattern)"

/// Whether `pattern` matches `text` in full.
private func fullyMatches(_ pattern: String, _ text: String) throws -> Bool {
  try Regex(pattern).wholeMatch(in: text) != nil
}

/// 500 values `domain` draws at random.
private func drawnValues<D: IntoDomain>(_ domain: D) -> [D.Value] {
  sampled(domain, seed: 0x5eed, count: 500)
}

/// The counterexample and pin lines of a property over `domain` that fails on every value, each
/// without its label.
private func smallestLines(_ domain: some Domain<String>) async -> [String] {
  let issues = await reported { reporting in
    await forAll(domain).seed(0x5eed).check(reporting: reporting) { value in
      #expect(value.isEmpty)
    }
  }
  let lines = (issues.only ?? "").split(separator: "\n").map(String.init)
  return ["counterexample:", "pin it:"].map { label in
    let line = lines.first { line in line.contains(label) } ?? ""
    return String(line[(line.range(of: label)?.upperBound ?? line.endIndex)...])
      .trimmingCharacters(in: .whitespaces)
  }
}

@Suite struct InternetTests {
  @Test func ipAddressesAreBothVersionsAndShrinkToZero() async throws {
    let drawn = drawnValues(ipAddresses())
    let edges = Set(ipAddresses().addresses.values)
    let plain = drawn.filter { address in !edges.contains(address) }
    let four = #"(?<part>[0-9]{1,3})(\.[0-9]{1,3}){3}"#
    #expect(try plain.contains { address in try fullyMatches(four, address) })
    #expect(plain.contains { address in address.contains(":") })
    #expect(drawn.filter(edges.contains).count > 500 / 16, "one try in 8 is an edge")
    #expect(await smallestLines(ipAddresses()) == ["\"0.0.0.0\"", ".example(\"0.0.0.0\")"])
  }

  @Test func aVersionSixAddressIsWrittenAsRFC5952WritesIt() {
    #expect(versionSixText([0, 0, 0, 0, 0, 0, 0, 0]) == "::")
    #expect(versionSixText([0, 0, 0, 0, 0, 0, 0, 1]) == "::1")
    #expect(versionSixText([0x2001, 0xdb8, 0, 0, 0, 0, 0, 1]) == "2001:db8::1")
    #expect(versionSixText([1, 0, 1, 0, 0, 1, 0, 0]) == "1:0:1::1:0:0")
    #expect(versionSixText([1, 0, 0, 1, 0, 0, 1, 1]) == "1::1:0:0:1:1")
    #expect(versionSixText([1, 2, 3, 4, 5, 6, 7, 0xabcd]) == "1:2:3:4:5:6:7:abcd")
    #expect(versionSixText([0, 0, 0, 0, 0, 0xffff, 0x7f00, 1]) == "::ffff:127.0.0.1")
    #expect(versionSixText([0, 0, 0, 0, 1, 0xffff, 0x7f00, 1]) == "::1:ffff:7f00:1")
    #expect(versionSixText([1, 0, 0, 0, 0, 0, 0, 0]) == "1::")
  }

  @Test func domainsAreHostNamesWithinTheirLength() async throws {
    let drawn = drawnValues(domains())
    #expect(try drawn.allSatisfy { name in try fullyMatches(hostPattern, name) }, "RFC 1123")
    #expect(drawn.allSatisfy { name in name.utf8.count <= mostHost })
    let marked = drawn.filter { name in name.contains("xn--") }
    #expect(!marked.isEmpty && marked.allSatisfy { name in name == "xn--bcher-kva.example" })
    #expect(drawn.contains { name in name.contains("-") && !name.contains("xn--") })
    #expect(drawn.contains { name in name.split(separator: ".").count == 4 })
    let tops = Set(drawn.compactMap { name in name.split(separator: ".").last.map(String.init) })
    #expect(tops == Set(topLevel))
    #expect(await smallestLines(domains()) == ["\"a.com\"", ".example(\"a.com\")"])
  }

  @Test func domainsTakeTheTopLevelDomainsGiven() {
    let long = String(repeating: "a", count: 63)
    let drawn = drawnValues(domains(elements("test", long)))
    #expect(drawn.allSatisfy { name in name.hasSuffix(".test") || name.hasSuffix(long) })
    #expect(drawn.allSatisfy { name in name.utf8.count <= mostHost })
    #expect(
      drawn.contains { name in name.split(separator: ".").dropLast().last != "a" },
      "a drawn label, not the stand-in")
  }

  @Test func aDrawnLabelNeverSaysItIsInternationalized() {
    #expect(plain("xn--bcher-kva") == "xa--bcher-kva")
    #expect(plain("xn-a") == "xn-a")
    #expect(plain("axn--b") == "axn--b")
  }

  @Test func aHostDropsItsLeadingLabelsToFit() {
    let labels = { (lengths: [Int]) in
      lengths.map { length in String(repeating: "a", count: length) }
    }
    #expect(withinHost(labels([63, 63, 63, 61])).count == mostHost, "253 fits")
    #expect(
      withinHost(labels([1, 63, 63, 63, 61])) == labels([63, 63, 63, 61]).joined(separator: "."))
    #expect(withinHost(labels([63, 63, 63, 63])) == labels([63, 63, 63]).joined(separator: "."))
    #expect(
      withinHost(labels([1, 1, 252])) == labels([1, 252]).joined(separator: "."), "a label stays")
  }

  @Test func emailsAreDotAtomsThatHTMLAcceptsToo() async throws {
    let atom = "[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+"
    let email = "\(atom)(\\.\(atom))*@\(hostPattern)"
    let html =
      "[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?"
      + "(?:\\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*"
    let drawn = drawnValues(emails())
    #expect(try drawn.allSatisfy { address in try fullyMatches(email, address) }, "dot-atom")
    #expect(try drawn.allSatisfy { address in try fullyMatches(html, address) }, "HTML")
    #expect(drawn.allSatisfy { address in address.utf8.count <= mostEmail })
    let locals = drawn.map { address in address.split(separator: "@")[0] }
    #expect(locals.allSatisfy { local in local.utf8.count <= 64 })
    #expect(locals.contains { local in local.contains(".") })
    #expect(drawn.contains("a+tag@example.com"))
  }

  /// From a plain email, as this test's first failure is, shrinking goes toward the simplest; from
  /// an edge, which no plain choices are said for, as in Rust, it stays among the edges.
  @Test func anEmailShrinksTowardTheSimplest() async {
    #expect(await smallestLines(emails()) == ["\"a@a.com\"", ".example(\"a@a.com\")"])
  }

  @Test func emailsTakeTheHostsGiven() {
    #expect(
      drawnValues(emails(elements("example.test"))).allSatisfy { address in
        address.hasSuffix("@example.test")
      })
  }

  @Test func aLocalPartLeavesRoomForItsHost() {
    let local = "abcdefghij.klmno"
    let host = { (length: Int) in String(repeating: "a", count: length) }
    #expect(localWithin(local, "a.com") == local)
    #expect(localWithin(local, host(mostEmail - 1 - local.count)) == local, "254 fits")
    #expect(localWithin(local, host(mostEmail - local.count)) == "abcdefghij.klmn")
    #expect(localWithin(local, host(mostEmail - 1 - 11)) == "abcdefghij", "no dot at the end")
    #expect(localWithin(local, host(mostEmail)) == "a", "at least one character")
  }

  @Test func anEmailDropsAHostsLeadingLabelsToFit() {
    let label = { (letter: String, length: Int) in String(repeating: letter, count: length) }
    let fits = [label("a", 63), label("b", 63), label("c", 63), label("d", 60)]
      .joined(separator: ".")
    #expect(fits.utf8.count == mostEmail - 2)
    #expect(hostWithinEmail(fits) == fits, "252 leaves room for one")
    let host = [label("a", 63), label("b", 63), label("c", 63), label("d", 61)]
      .joined(separator: ".")
    #expect(host.utf8.count == mostHost)
    #expect(hostWithinEmail(host) == String(host.dropFirst(64)), "the leading label goes")
    let two = label("a", 200) + "." + label("b", 60)
    #expect(hostWithinEmail(two) == two, "a label stays")
  }

  /// A host of `length` characters, from 193 to 253: three labels of 63, then a top-level domain
  /// of what's left, so an email at it has room for 61 to 0 characters of local part.
  private static func hostOf(_ length: Int) -> String {
    String(repeating: String(repeating: "a", count: 63) + ".", count: 3)
      + String(repeating: "b", count: length - 192)
  }

  @Test func anEmailAtALongHostIsADotAtomWithinItsLength() throws {
    let atom = "[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+"
    let email = "\(atom)(\\.\(atom))*@\(hostPattern)"
    let drawn = drawnValues(emails(integers().atLeast(193).atMost(253).map(Self.hostOf)))
    #expect(try drawn.allSatisfy { address in try fullyMatches(email, address) }, "dot-atom")
    #expect(drawn.allSatisfy { address in address.utf8.count <= mostEmail })
    let locals = drawn.map { address in address.split(separator: "@")[0] }
    #expect(locals.contains { local in local.contains(".") })
  }

  @Test func urlsAreAsAParserLeavesThem() async throws {
    let url = try Regex(
      "(?<scheme>https?)://(?<host>\(hostPattern))(:(?<port>[0-9]+))?/(?<path>[^?#]*)"
        + "(\\?(?<query>[^#]*))?(#(?<fragment>.*))?")
    let parts = try drawnValues(urls()).map { text in try #require(try url.wholeMatch(in: text)) }
    for part in parts {
      let own = part["scheme"]?.substring == "https" ? 443 : 80
      if let port = part["port"]?.substring.flatMap({ port in Int(port) }) {
        #expect(port != own && port >= 1)
      }
      let segments = (part["path"]?.substring ?? "").split(
        separator: "/", omittingEmptySubsequences: false)
      #expect(segments.allSatisfy { segment in segment != "." && segment != ".." })
      #expect(segments.count <= 3)
      let query = String(part["query"]?.substring ?? "")
      #expect(!query.contains("'"))
    }
    let filled = { (part: Regex<AnyRegexOutput>.Match, name: String) in
      !(part[name]?.substring ?? "").isEmpty
    }
    #expect(parts.contains { part in part["scheme"]?.substring == "http" })
    #expect(parts.contains { part in filled(part, "port") })
    #expect(parts.contains { part in filled(part, "query") })
    #expect(parts.contains { part in filled(part, "fragment") })
    #expect(parts.contains { part in (part["path"]?.substring ?? "").contains("/") })
    #expect(await smallestLines(urls()).first == "\"https://a.com/\"")
  }

  @Test func urlsTakeTheHostsGiven() {
    #expect(
      drawnValues(urls(elements("example.test"))).allSatisfy { url in
        url.contains("://example.test")
      })
  }

  @Test func aPortIsNeverTheSchemesOwn() {
    #expect(otherThanOwn("https", 442) == 442)
    #expect(otherThanOwn("https", 443) == 444)
    #expect(otherThanOwn("https", 80) == 80)
    #expect(otherThanOwn("http", 79) == 79)
    #expect(otherThanOwn("http", 80) == 81)
    #expect(otherThanOwn("http", 65_534) == 65_535)
  }
}
