import Foundation
import Testing

@testable import Proptastic

extension Manifest {
  /// The text of a manifest of `properties`, a line each, in the order given.
  static func text(_ properties: [ManifestProperty]) -> String {
    text(lines: properties.map(\.json.text))
  }
}

@Suite struct ManifestTests {
  func property(_ id: String, tries: Int = 100) -> ManifestProperty {
    ManifestProperty(
      id: id, class: "Module.Suite", method: "sum()", signature: "sum()", key: id,
      domains: "Digits", seed: "0x5eed", seeded: "chain", tries: tries, budget: nil,
      profile: "local", at: .init(path: "Module/SumTests.swift", line: 12))
  }

  @Test func aPropertyIsWrittenAsALineInTheContractsOrder() {
    var timed = property("M.S/b()")
    timed.budget = "2s"
    timed.at = nil
    timed.task = "test"
    timed.displayName = "sum keeps \"every\" digit"
    #expect(
      Manifest.text([property("M.S/a()"), timed]) == """
        {"schema":"proptastic.manifest/v1","edition":"swift","properties":[
        {"id":"M.S/a()","class":"Module.Suite","method":"sum()","signature":"sum()","key":"M.S/a()",\
        "domains":"Digits","seed":"0x5eed","seeded":"chain","tries":100,"budget":null,\
        "profile":"local","at":{"path":"Module/SumTests.swift","line":12},"displayName":null},
        {"id":"M.S/b()","class":"Module.Suite","method":"sum()","signature":"sum()","key":"M.S/b()",\
        "domains":"Digits","seed":"0x5eed","seeded":"chain","tries":100,"budget":"2s",\
        "profile":"local","at":null,"task":"test","displayName":"sum keeps \\"every\\" digit"}
        ]}

        """)
  }

  @Test func aManifestIsReadAsItIsWritten() throws {
    var timed = property("M.S/b()")
    timed.budget = "2s"
    timed.at = nil
    timed.task = "test"
    timed.displayName = "sum keeps every digit"
    let properties = [property("M.S/a()"), timed]
    #expect(Manifest.properties(Manifest.text(properties)) == properties)
  }

  @Test func whatIsntAV1ManifestIsNone() {
    let text = Manifest.text([property("M.S/a()")])
    #expect(Manifest.properties("{") == nil)
    #expect(Manifest.properties("[]") == nil)
    #expect(
      Manifest.properties(text.replacingOccurrences(of: "manifest/v1", with: "manifest/v2")) == nil)
    #expect(Manifest.properties(#"{"schema":"proptastic.manifest/v1"}"#) == nil)
    #expect(
      Manifest.properties(text.replacingOccurrences(of: "\"tries\":100", with: "\"tries\":\"a\""))
        == nil)
    let at = text.replacingOccurrences(of: "\"line\":12", with: "\"line\":\"12\"")
    #expect(Manifest.properties(at)?.first?.at == nil)
    let path = text.replacingOccurrences(
      of: "\"path\":\"Module/SumTests.swift\"", with: "\"path\":1")
    #expect(Manifest.properties(path)?.first?.at == nil)
  }

  @Test(arguments: [
    "id", "class", "method", "signature", "key", "domains", "seed", "seeded", "profile",
  ])
  func aPropertyMissingAFieldIsNone(field: String) {
    var json: [String: Any] = [
      "id": "a", "class": "b", "method": "c", "signature": "d", "key": "e", "domains": "f",
      "seed": "0x1", "seeded": "chain", "tries": 1, "profile": "local",
    ]
    #expect(ManifestProperty(json: json) != nil)
    json[field] = nil
    #expect(ManifestProperty(json: json) == nil)
  }

  @Test func recordingKeepsOnePropertyAnIDInOrderOfID() throws {
    let dir = scratch().appendingPathComponent("build/proptastic")
    let ids = (0..<12).map { "M.S/p\(String($0, radix: 16))()" }
    for id in ids.reversed() {
      try Manifest.record(property(id), in: dir)
    }
    try Manifest.record(property(ids[3], tries: 7), in: dir)
    let file = dir.appendingPathComponent("properties.json")
    var expected = ids.map { property($0) }
    expected[3].tries = 7
    #expect(Manifest.properties(contents(file) ?? "") == expected)
    #expect(
      FileManager.default.fileExists(atPath: dir.appendingPathComponent("properties.lock").path))
  }

  @Test func ofTwoLinesWithOneIDTheLaterIsKept() throws {
    let dir = scratch()
    let twice = Manifest.text([property("M.S/a()", tries: 1), property("M.S/a()", tries: 2)])
    try written(twice, to: dir.appendingPathComponent("properties.json"))
    try Manifest.record(property("M.S/b()"), in: dir)
    let recorded = Manifest.properties(
      contents(dir.appendingPathComponent("properties.json")) ?? "")
    #expect(recorded == [property("M.S/a()", tries: 2), property("M.S/b()")])
  }

  @Test func aPropertyAnotherProcessRecordsBetweenTwoIsKept() throws {
    let dir = scratch()
    try Manifest.record(property("M.S/b()"), in: dir)
    let theirs = Manifest.Lines([property("M.S/c()")]).text
    try written(theirs, to: dir.appendingPathComponent("properties.json"))
    try Manifest.record(property("M.S/a()"), in: dir)
    let recorded = Manifest.properties(
      contents(dir.appendingPathComponent("properties.json")) ?? "")
    #expect(recorded == [property("M.S/a()"), property("M.S/c()")])
  }

  @Test func whatWasWrittenIsKept() throws {
    let (dir, last) = (scratch(), Manifest.Last())
    try Manifest.record(property("M.S/a()"), in: dir, keeping: last)
    let kept = try #require(last.kept)
    #expect(kept.text == contents(dir.appendingPathComponent("properties.json")))
    #expect(kept.lines.text == kept.text)
  }

  @Test func whatWasWrittenLastIsReadOnlyWhereTheFileSaysOtherwise() {
    let kept = Manifest.Lines([property("M.S/kept()")])
    let last = (text: "as written", lines: kept)
    let read = Manifest.Lines([property("M.S/read()")]).text
    #expect(Manifest.Lines.known(last, "as written").text == kept.text)
    #expect(Manifest.Lines.known(last, read).text == read)
    #expect(Manifest.Lines.known(nil, read).text == read)
    #expect(Manifest.Lines.known(last, nil).text == Manifest.Lines([]).text)
  }

  @Test func aManifestThatCantBeReadIsWrittenAfresh() throws {
    let dir = scratch()
    try written("{ not json", to: dir.appendingPathComponent("properties.json"))
    try Manifest.record(property("M.S/a()"), in: dir)
    #expect(
      contents(dir.appendingPathComponent("properties.json"))
        == Manifest.text([property("M.S/a()")]))
  }

  @Test func propertiesRecordedAtOnceAreEachKept() async throws {
    let dir = scratch()
    await withTaskGroup(of: Void.self) { group in
      for index in 0..<16 {
        group.addTask { try? Manifest.record(property("M.S/p\(index)()"), in: dir) }
      }
    }
    let recorded = Manifest.properties(
      contents(dir.appendingPathComponent("properties.json")) ?? "")
    #expect(recorded?.count == 16)
  }

  @Test func aLockThatCantBeOpenedIsAnError() throws {
    let file = scratch().appendingPathComponent("none/properties.lock")
    #expect(throws: FileError(file, "can't be opened to lock")) {
      try Lock.holding(file) { () throws(FileError) in }
    }
  }

  @Test func aManifestInAFolderThatCantBeMadeIsAnError() throws {
    let root = scratch()
    try written("a file", to: root.appendingPathComponent("taken"))
    let dir = root.appendingPathComponent("taken/proptastic")
    #expect(throws: FileError(dir, "can't be made")) { try Manifest.record(property("a"), in: dir) }
  }

  @Test func aManifestThatCantBeLockedOrWrittenSaysSo() throws {
    let dir = scratch()
    let lock = dir.appendingPathComponent("properties.lock")
    try FileManager.default.createDirectory(at: lock, withIntermediateDirectories: true)
    #expect(throws: FileError(lock, "can't be opened to lock")) {
      try Manifest.record(property("a"), in: dir)
    }
    let other = scratch()
    let file = other.appendingPathComponent("properties.json")
    try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
    #expect(throws: FileError(file, "can't be moved into place")) {
      try Manifest.record(property("a"), in: other)
    }
  }

  @Test func whatTheLockedBodyThrowsIsThrown() throws {
    let file = scratch().appendingPathComponent("a.lock")
    let refused = FileError(file, "refused")
    #expect(throws: refused) { try Lock.holding(file) { () throws(FileError) in throw refused } }
    #expect(try Lock.holding(file) { () throws(FileError) in 7 } == 7)
  }
}
