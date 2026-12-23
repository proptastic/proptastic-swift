import Proptastic

/// The top-level domains `domains()` draws under: common ones, and the reserved one.
let topLevel = ["com", "org", "net", "io", "dev", "example"]

/// A host name's label: letters, digits and hyphens, 1 to 63, no hyphen at either end.
let labelPattern = "[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?"

/// The most characters a host name has, without its trailing dot.
let mostHost = 253

/// Host names, RFC 1123's: one to three labels of letters, digits and hyphens, then a top-level
/// domain, `com`, `org`, `net`, `io`, `dev` or the reserved `example`, at most 253 characters,
/// lower case. Edges include a 63-character label, a label of digits only and an internationalized
/// name's `xn--` form. A counterexample shrinks toward `a.com`. Provisional: a minor release
/// may change what's drawn.
///
/// ```swift
/// await forAll(domains()).check { host in #expect(host.count <= 253) }
/// ```
public func domains() -> Edges<Hosts<Elements<String>>> {
  domains(elements(topLevel)).edges(
    "0.com", "a-b.com", "xn--bcher-kva.example", String(repeating: "a", count: 63) + ".com",
    "a.b.c.org")
}

/// Host names as `domains()` draws them, under the top-level domains `topLevel` draws, dropping
/// leading labels to keep within 253 characters: `domains(elements("test"))`.
public func domains<D: IntoDomain>(_ topLevel: D) -> Hosts<D.AsDomain> where D.Value == String {
  Hosts(
    topLevel: topLevel.asDomain, labels: lists(strings().matching(labelPattern)).ofSize(atMost: 3))
}

/// Host names: made by `domains()` and `domains(_:)`.
public struct Hosts<D: Domain>: Domain where D.Value == String {
  /// The top-level domains.
  let topLevel: D
  /// The labels before the top-level domain.
  let labels: Lists<Matching>

  /// Up to three labels, `a` where there are none, then the top-level domain, within 253
  /// characters.
  public func draw(_ source: Source) -> String {
    var labels = source.draw(self.labels).map(plain)
    if labels.isEmpty {
      labels.append("a")
    }
    labels.append(source.draw(topLevel))
    return withinHost(labels)
  }
}

/// `label`, with the `xn--` that marks an internationalized name made `xa--`: a drawn label isn't
/// one, and a parser checks a label that says it is.
func plain(_ label: String) -> String {
  label.hasPrefix("xn--") ? "xa--" + label.dropFirst(4) : label
}

/// `labels` joined by dots, its leading labels dropped while it's longer than a host name may be
/// and more than one label stands before the top-level domain's.
func withinHost(_ labels: [String]) -> String {
  within(labels, most: mostHost)
}

/// `labels` joined by dots, its leading labels dropped while it's longer than `most` and more than
/// one label stands before the top-level domain's.
func within(_ labels: [String], most: Int) -> String {
  var labels = ArraySlice(labels)
  var host = labels.joined(separator: ".")
  while host.utf8.count > most && labels.count > 2 {
    labels = labels.dropFirst()
    host = labels.joined(separator: ".")
  }
  return host
}
