import Proptastic

/// An email's local part: RFC 5322's dot-atom, up to three atoms of up to 16 characters.
let localPart = #"[a-z0-9!#$%&'*+/=?^_`{|}~-]{1,16}(\.[a-z0-9!#$%&'*+/=?^_`{|}~-]{1,16}){0,2}"#

/// The most characters an email has, as a forward or reverse path allows.
let mostEmail = 254

/// Email addresses that RFC 5322's dot-atom and HTML's valid email address both accept (decision
/// 94): a local part of letters, digits, `!#$%&'*+/=?^_{|}~-` and the backtick, in up to three
/// atoms between dots, then `@` and a host name as `domains()` draws it. No quoted local part,
/// comment or address literal, which many validators refuse. At most 254 characters. A
/// counterexample shrinks toward `a@a.com`. Provisional (decision 83).
///
/// ```swift
/// await forAll(emails()).check { email in
///   #expect(email.split(separator: "@").count == 2)
///   #expect(email.count <= 254)
/// }
/// ```
public func emails() -> Edges<Emails<Edges<Hosts<Elements<String>>>>> {
  emails(domains()).edges(
    "a+tag@example.com", "first.last@example.com", "!#$%&'*+/=?^_`{|}~-@example.com", "0@a.io")
}

/// Email addresses as `emails()` draws them, at the hosts `hosts` draws:
/// `emails(domains(elements("test")))`.
public func emails<H: IntoDomain>(_ hosts: H) -> Emails<H.AsDomain> where H.Value == String {
  Emails(hosts: hosts.asDomain, local: strings().matching(localPart))
}

/// Email addresses: made by `emails()` and `emails(_:)`.
public struct Emails<H: Domain>: Domain where H.Value == String {
  /// The hosts.
  let hosts: H
  /// The local parts.
  let local: Matching

  /// A local part, then a host, the local part cut to leave room for the host.
  public func draw(_ source: Source) -> String {
    let local = source.draw(self.local)
    let host = source.draw(hosts)
    return localWithin(local, host) + "@" + host
  }
}

/// As much of `local` as leaves room for `@` and `host` in an email, but at least its first
/// character, and never ending in a dot, which ends no dot-atom.
func localWithin(_ local: String, _ host: String) -> String {
  let room = max(mostEmail - host.utf8.count - 1, 1)
  var kept = local.utf8.prefix(room)
  while kept.last == UInt8(ascii: ".") {
    kept = kept.dropLast()
  }
  return String(local[..<kept.endIndex])
}
