import Proptastic

/// A URL's path segment: unreserved and sub-delimiters, `:` and `@`, never `.` or `..`.
let segmentPattern = "[A-Za-z0-9_~!$&'()*+,;=:@-][A-Za-z0-9._~!$&'()*+,;=:@-]{0,11}"

/// A URL's query: as a segment's characters, `/` and `?`, but `'`, which a parser escapes.
let queryPattern = "[A-Za-z0-9._~!$&()*+,;=:@/?-]{0,16}"

/// A URL's fragment: as a query's, and `'`.
let fragmentPattern = "[A-Za-z0-9._~!$&'()*+,;=:@/?-]{0,16}"

/// Absolute `https` and `http` URLs in RFC 3986's form that a WHATWG URL parser leaves as they are:
/// a host as `domains()` draws it, a port only when it isn't the scheme's own, a path of up to
/// three segments, never `.` or `..`, then an optional query and fragment. A counterexample shrinks
/// toward `https://a.com/`. Provisional: a minor release may change what's drawn.
///
/// ```swift
/// await forAll(urls()).check { url in #expect(URL(string: url)?.absoluteString == url) }
/// ```
public func urls() -> URLs<Edges<Hosts<Elements<String>>>> {
  urls(domains())
}

/// URLs as `urls()` draws them, at the hosts `hosts` draws: `urls(domains(elements("test")))`.
public func urls<H: IntoDomain>(_ hosts: H) -> URLs<H.AsDomain> where H.Value == String {
  URLs(
    hosts: hosts.asDomain, schemes: elements("https", "http"),
    ports: optionals(integers(UInt16.self).withoutWidths().atLeast(1).atMost(65_534)),
    path: lists(strings().matching(segmentPattern)).ofSize(atMost: 3),
    query: optionals(strings().matching(queryPattern)),
    fragment: optionals(strings().matching(fragmentPattern)))
}

/// URLs: made by `urls()` and `urls(_:)`.
public struct URLs<H: Domain>: Domain where H.Value == String {
  /// The hosts.
  let hosts: H
  /// The schemes, `https` first.
  let schemes: Elements<String>
  /// The ports, none first.
  let ports: Optionals<Integers<UInt16>>
  /// The path's segments.
  let path: Lists<Matching>
  /// The query, none first.
  let query: Optionals<Matching>
  /// The fragment, none first.
  let fragment: Optionals<Matching>

  /// A scheme, a host, a port maybe, a path, then a query and a fragment maybe.
  public func draw(_ source: Source) -> String {
    let scheme = source.draw(schemes)
    var url = scheme + "://" + source.draw(hosts)
    if let port = source.draw(ports) {
      url += ":\(otherThanOwn(scheme, port))"
    }
    url += "/" + source.draw(path).joined(separator: "/")
    if let query = source.draw(query) {
      url += "?" + query
    }
    if let fragment = source.draw(fragment) {
      url += "#" + fragment
    }
    return url
  }
}

/// `port`, one of 1 to 65534, made one of 1 to 65535 other than `scheme`'s own: those from the
/// scheme's own on move up by one.
func otherThanOwn(_ scheme: String, _ port: UInt16) -> UInt16 {
  let own: UInt16 = scheme == "https" ? 443 : 80
  return port >= own ? port + 1 : port
}
