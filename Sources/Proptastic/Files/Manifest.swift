import Foundation

/// The manifest, `properties.json` in proptastic's directory, `proptastic.manifest/v1`: every
/// property a run has checked since the directory was made, the newest run of each, one a line in
/// order of `id` (decision 29). No host can tell a property from a plain test, so this is how a
/// tool knows which tests are properties, and where each `forAll` is.
///
/// Each property records its line once its pinned examples pass, replacing the line its `id` had.
/// Processes running at once, as SwiftPM runs them, and Swift Testing's parallel tests take turns
/// under a lock on `properties.lock` beside it.
enum Manifest {
  /// The manifest's file name, in proptastic's directory.
  static let file = "properties.json"
  /// The lock writers take turns under, in proptastic's directory.
  static let lock = "properties.lock"
  /// The format and its major version.
  static let schema = "proptastic.manifest/v1"

  /// Records `property` in the manifest in proptastic's directory `dir`: in its place in order of
  /// `id`, over the line its `id` had, the rest kept as they were. A manifest that can't be read
  /// as one is written afresh.
  static func record(_ property: ManifestProperty, in dir: URL) throws(FileError) {
    try Folder.make(dir)
    let file = dir.appendingPathComponent(Self.file)
    try Lock.holding(dir.appendingPathComponent(lock)) { () throws(FileError) in
      let kept = (try? Store.read(file)).flatMap { $0 }.flatMap(Self.properties) ?? []
      var byID = Dictionary(kept.map { ($0.id, $0) }) { _, later in later }
      byID[property.id] = property
      try Store.replace(file, with: text(byID.keys.sorted().compactMap { byID[$0] }))
    }
  }

  /// A manifest's text as the editions write it: the schema and the edition, then each property
  /// on a line of its own, its fields in the contract's order.
  static func text(_ properties: [ManifestProperty]) -> String {
    let lines = properties.map(\.json.text).joined(separator: ",\n")
    return
      "{\"schema\":\(JSON.quoted(schema)),\"edition\":\"swift\",\"properties\":[\n\(lines)\n]}\n"
  }

  /// The properties a manifest's `text` holds; nil when it isn't a v1 manifest whose every
  /// property can be read.
  static func properties(_ text: String) -> [ManifestProperty]? {
    let read = try? JSON.read(Data(text.utf8))
    guard let manifest = read as? [String: Any], manifest["schema"] as? String == schema,
      let properties = manifest["properties"] as? [[String: Any]]
    else { return nil }
    let kept = properties.compactMap(ManifestProperty.init(json:))
    return kept.count == properties.count ? kept : nil
  }
}

/// One property, as its newest run recorded it: the contract's `manifest` fields, in order.
struct ManifestProperty: Equatable {
  /// Its exact id: `Module.Suite/sortKeepsSize()`.
  var id: String
  /// The module and suites.
  var `class`: String
  /// The test's name, as a failure's header prints it, before any display name.
  var method: String
  /// The name the random stream is keyed on.
  var signature: String
  /// The key of its corpus.
  var key: String
  /// The domains' shape.
  var domains: String
  /// This run's seed, `0x` and hex digits.
  var seed: String
  /// Where the seed came from: `chain`, `setting` or `random`.
  var seeded: String
  /// The tries the run allows.
  var tries: Int
  /// The time budget, as said, or nil.
  var budget: String?
  /// `local`, `pr` or `nightly`.
  var profile: String
  /// Where its `forAll` is called.
  var at: Place?
  /// The host's task that ran it, nil where the edition can't tell (decision 75): written only
  /// when there's one.
  var task: String?
  /// The name the test's framework shows for it, where the code gives one, `@Test("…")`: written
  /// last, null where there's none (decision 180).
  var displayName: String?

  /// A place in a test's source: its file as `#fileID` gives it, and the line.
  struct Place: Equatable {
    var path: String
    var line: Int

    /// As the manifest's `at` and an event's `location` write it: `{"path":…,"line":…}`.
    var json: JSON { .object([("path", .string(path)), ("line", .number(line))]) }
  }

  /// The line the manifest writes.
  var json: JSON {
    var fields: [(String, JSON)] = [
      ("id", .string(id)), ("class", .string(`class`)), ("method", .string(method)),
      ("signature", .string(signature)), ("key", .string(key)), ("domains", .string(domains)),
      ("seed", .string(seed)), ("seeded", .string(seeded)), ("tries", .number(tries)),
      ("budget", .optional(budget)), ("profile", .string(profile)), ("at", at.map(\.json) ?? .null),
    ]
    if let task { fields.append(("task", .string(task))) }
    fields.append(("displayName", .optional(displayName)))
    return .object(fields)
  }
}

extension ManifestProperty {
  /// The property a manifest's line holds, as read; nil when a field it needs is missing.
  init?(json: [String: Any]) {
    func text(_ field: String) -> String? { json[field] as? String }
    guard let id = text("id"), let kind = text("class"), let method = text("method"),
      let signature = text("signature"), let key = text("key"), let domains = text("domains"),
      let seed = text("seed"), let seeded = text("seeded"), let tries = json["tries"] as? Int,
      let profile = text("profile")
    else { return nil }
    let at = (json["at"] as? [String: Any]).flatMap { at in
      (at["path"] as? String).flatMap { path in
        (at["line"] as? Int).map { Place(path: path, line: $0) }
      }
    }
    self.init(
      id: id, class: kind, method: method, signature: signature, key: key, domains: domains,
      seed: seed, seeded: seeded, tries: tries, budget: text("budget"), profile: profile, at: at,
      task: text("task"), displayName: text("displayName"))
  }
}
