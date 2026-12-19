import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticModels

/// A models folder of its own, `files` written into its `tla`, each by its name.
private func models(_ files: [String: String]) throws -> URL {
  let folder = scratch().appendingPathComponent("models")
  let tla = folder.appendingPathComponent("tla")
  try FileManager.default.createDirectory(at: tla, withIntermediateDirectories: true)
  for (name, text) in files { try Data(text.utf8).write(to: tla.appendingPathComponent(name)) }
  return folder
}

/// What `body` threw; nil when it didn't.
private func failure(_ body: () throws(ModelsFailure) -> Void) -> ModelsFailure? {
  do {
    try body()
    return nil
  } catch {
    return error
  }
}

/// Why `body` threw, as it says.
private func refusal(_ body: () throws(ModelsFailure) -> Void) -> String {
  do {
    try body()
    return "none"
  } catch {
    return error.description
  }
}

@Suite struct ModelsTests {
  @Test func theSpecsAreThoseWithAConfigOfTheirOwnName() throws {
    let folder = try models([
      "B.tla": "", "B.cfg": "", "A.tla": "", "A.cfg": "", "C.cfg": "", "D.tla": "",
    ])
    #expect(ModelsPlace(models: folder, tlc: nil).specs == ["A", "B"])
    #expect(ModelsPlace(models: scratch(), tlc: nil).specs.isEmpty)
  }

  @Test func withoutTLCASpecCantBeChecked() throws {
    let folder = try models(["A.tla": "", "A.cfg": "", "B.tla": "", "B.cfg": ""])
    let place = ModelsPlace(models: folder, tlc: nil)
    let tla = folder.appendingPathComponent("tla/A.tla").path
    #expect(
      refusal { () throws(ModelsFailure) in _ = try place.built(lake: Lake([:])) }
        == "proptastic: set PROPTASTIC_TLC to TLC's tla2tools.jar, to check \(tla)")
    #expect(
      failure { () throws(ModelsFailure) in _ = try place.built(lake: Lake([:])) }
        == ModelsFailure(
          description: "proptastic: set PROPTASTIC_TLC to TLC's tla2tools.jar, to check \(tla)"))
    #expect(
      refusal { () throws(ModelsFailure) in try place.checked() }
        == "proptastic: set PROPTASTIC_TLC to TLC's tla2tools.jar, to check \(tla)")
  }

  @Test func aSpecThatCantBeReadOrFollowedIsSaid() throws {
    let tlc = TLC(jar: URL(fileURLWithPath: "/tla2tools.jar"), environment: [:])
    let unread = try models(["A.cfg": ""])
    let place = ModelsPlace(models: unread, tlc: tlc)
    #expect(
      refusal { () throws(ModelsFailure) in _ = try place.dumped("A", into: scratch()) }
        .hasPrefix("proptastic: couldn't read \(unread.appendingPathComponent("tla/A.tla").path): ")
    )
    let unconfigured = try models(["A.tla": ""])
    #expect(
      refusal { () throws(ModelsFailure) in
        _ = try ModelsPlace(models: unconfigured, tlc: tlc).dumped("A", into: scratch())
      }.hasPrefix(
        "proptastic: couldn't read \(unconfigured.appendingPathComponent("tla/A.cfg").path): "))
    let unfollowed = try models(["A.tla": "VARIABLE x", "A.cfg": ""])
    #expect(
      refusal { () throws(ModelsFailure) in
        _ = try ModelsPlace(models: unfollowed, tlc: tlc).dumped("A", into: scratch())
      }
        == "proptastic: \(unfollowed.appendingPathComponent("tla/A").path).tla can't be followed: "
        + "the spec has no MODULE line")
  }

  @Test func aGraphIsTheSameWhateverItsLinesOrder() throws {
    let folder = try models(["one.dot": "a\nb\n", "two.dot": "b\na", "three.dot": "a\nc\n"])
    let file = { (name: String) in folder.appendingPathComponent("tla/" + name) }
    #expect(ModelsPlace.same(file("one.dot"), file("two.dot")))
    #expect(!ModelsPlace.same(file("one.dot"), file("three.dot")))
    #expect(!ModelsPlace.same(file("one.dot"), file("none.dot")))
    #expect(!ModelsPlace.same(file("none.dot"), file("one.dot")))
  }

  @Test func theModelsAreWhereTheSettingsSay() throws {
    let place = ModelsPlace(
      filePath: #filePath, ["PROPTASTIC_MODELS": " Fixtures/models ", "PROPTASTIC_TLC": "tlc.jar"])
    #expect(place.models.path.hasSuffix("/Fixtures/models"))
    #expect(
      FileManager.default.fileExists(atPath: place.tla.appendingPathComponent("Counter.tla").path))
    #expect(place.tlc?.jar.path.hasSuffix("/tlc.jar") ?? false)
    let unset = ModelsPlace(filePath: #filePath, ["PROPTASTIC_MODELS": " ", "PROPTASTIC_TLC": ""])
    #expect(unset.models.lastPathComponent == "models")
    #expect(unset.tlc == nil)
    let current = FileManager.default.currentDirectoryPath
    let outside = ModelsPlace(filePath: "/proptastic-tests/outside/Tests.swift", [:])
    #expect(outside.models.path == current + "/models")
    #expect(ModelSettings.models == Setting.models.variable)
    #expect(ModelSettings.tlc == Setting.tlc.variable)
  }

  @Test func theModelsArePublicWaysAreThePackagesOwn() throws {
    let package = scratch()
    try Data("// swift-tools-version: 6.2\n".utf8).write(
      to: package.appendingPathComponent("Package.swift"))
    let test = package.appendingPathComponent("Tests/ModelsTests/ModelsTests.swift").path
    try Models.build(filePath: test)
    try Models.check(filePath: test)
    let tla = package.appendingPathComponent("models/tla")
    try FileManager.default.createDirectory(at: tla, withIntermediateDirectories: true)
    try Data("VARIABLE x".utf8).write(to: tla.appendingPathComponent("A.tla"))
    try Data().write(to: tla.appendingPathComponent("A.cfg"))
    #expect(throws: (any Error).self) { try Models.build(filePath: test) }
    #expect(
      refusal { () throws(ModelsFailure) in
        _ = try Models.built(filePath: test, [:])
      } == "proptastic: set PROPTASTIC_TLC to TLC's tla2tools.jar, to check models/tla/A.tla")
    #expect(throws: (any Error).self) { try Models.check(filePath: test) }
  }

  @Test func whatTheBuildDidIsPrintedEvenWhenItFails() throws {
    let package = scratch()
    try Data().write(to: package.appendingPathComponent("Package.swift"))
    let lean = package.appendingPathComponent("models/lean")
    try FileManager.default.createDirectory(at: lean, withIntermediateDirectories: true)
    try Data().write(to: lean.appendingPathComponent("lakefile.toml"))
    let test = package.appendingPathComponent("Tests/ModelsTests/ModelsTests.swift").path
    let noLake = ["PATH": "/nowhere", "HOME": "/nowhere"]
    let unbuilt =
      "proptastic: Lean's lake isn't installed, so the Lean models in models/lean weren't built: "
      + "install elan (https://lean-lang.org/install), which installs the Lean its "
      + "lean-toolchain names. A property that follows one fails until it's built.\n"
    var printed: [String] = []
    try Models.build(filePath: test, noLake) { text in printed.append(text) }
    #expect(printed == [unbuilt])
    let tla = package.appendingPathComponent("models/tla")
    try FileManager.default.createDirectory(at: tla, withIntermediateDirectories: true)
    try Data().write(to: tla.appendingPathComponent("A.tla"))
    try Data().write(to: tla.appendingPathComponent("A.cfg"))
    printed = []
    #expect(
      refusal { () throws(ModelsFailure) in
        try Models.build(filePath: test, noLake) { text in printed.append(text) }
      } == "proptastic: set PROPTASTIC_TLC to TLC's tla2tools.jar, to check models/tla/A.tla")
    #expect(printed == [unbuilt])
  }

  @Test func theWorkIsDoneInAFolderOfItsOwnRemovedAfter() throws {
    let temporary = scratch()
    var place = ModelsPlace(models: scratch(), tlc: nil)
    place.temporary = temporary
    #expect(try place.built(lake: Lake([:])).isEmpty)
    try place.checked()
    #expect(try FileManager.default.contentsOfDirectory(atPath: temporary.path).isEmpty)
    let file = temporary.appendingPathComponent("file")
    try Data().write(to: file)
    place.temporary = file
    #expect(
      refusal { () throws(ModelsFailure) in _ = try place.built(lake: Lake([:])) }
        .hasPrefix("proptastic: couldn't make \(file.path)/proptastic-tlc-"))
    #expect(
      refusal { () throws(ModelsFailure) in try place.checked() }
        .hasPrefix("proptastic: couldn't make \(file.path)/proptastic-tlc-"))
  }

  @Test func buildingTheModelsImportsNeitherTestingNorXCTest() throws {
    let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Sources/ProptasticModels")
    // Its Swift files: the catalog beside them, ProptasticModels.docc, is the reference's.
    let files = try FileManager.default.contentsOfDirectory(atPath: sources.path)
      .filter { file in file.hasSuffix(".swift") }
    #expect(files.contains("Models.swift"))
    for file in files {
      let text = try String(contentsOf: sources.appendingPathComponent(file), encoding: .utf8)
      let imports = text.split(separator: "\n").filter { line in line.hasPrefix("import ") }
      #expect(imports.allSatisfy { line in line == "import Foundation" }, "\(file): \(imports)")
    }
  }

  @Test func aSpecTooBigForAGraphIsSaid() throws {
    let place = ModelsPlace(models: URL(fileURLWithPath: "/m"), tlc: nil)
    #expect(
      place.undumped("Big")
        == "proptastic: /m/tla/Big.tla has more than 10,000 states, too many for a graph worth "
        + "committing, so none is written: a test follows it by TLC traces")
    let package = scratch()
    try Data().write(to: package.appendingPathComponent("Package.swift"))
    let built = ModelsPlace(filePath: package.appendingPathComponent("Tests/A.swift").path, [:])
    #expect(
      built.undumped("BigCounter")
        == "proptastic: models/tla/BigCounter.tla has more than 10,000 states, too many for a "
        + "graph worth committing, so none is written: a test follows it by TLC traces")
  }

  @Test func aFileIsNamedFromThePackagesRoot() {
    let file = { (path: String) in URL(fileURLWithPath: path) }
    var place = ModelsPlace(models: file("/p/models"), tlc: nil)
    #expect(place.named(file("/p/models/tla/A.tla")) == "/p/models/tla/A.tla")
    place.root = file("/p")
    #expect(place.named(file("/p/models/tla/A.tla")) == "models/tla/A.tla")
    #expect(place.named(file("/p/models/../models/lean")) == "models/lean")
    #expect(place.named(file("/pq/models/tla/A.tla")) == "/pq/models/tla/A.tla")
    #expect(place.named(file("/elsewhere/A.tla")) == "/elsewhere/A.tla")
    place.root = file("/q/../p")
    #expect(place.named(file("/p/models/tla/A.tla")) == "models/tla/A.tla")
    place.root = file("/")
    #expect(place.named(file("/models/tla/A.tla")) == "models/tla/A.tla")
  }

  @Test func lakeIsLookedForOnThePathThenWhereElanPutsIt() {
    let places = { (environment: [String: String]) in Lake(environment).places.map(\.path) }
    #expect(
      places(["PATH": "/a:/b", "ELAN_HOME": "/elan", "HOME": "/home"]) == ["/a", "/b", "/elan/bin"])
    #expect(places(["ELAN_HOME": "", "HOME": "/home"]) == ["/home/.elan/bin"])
    #expect(places(["USERPROFILE": "/user"]) == ["/user/.elan/bin"])
    #expect(places([:]).isEmpty)
  }

  @Test func aFolderThatIsntALakeProjectOrHasNoLakeBuildsNothing() throws {
    let project = scratch()
    let lake = Lake(["PATH": "/nowhere", "HOME": "/nowhere"])
    #expect(try lake.built(project, under: scratch()).isEmpty)
    try Data().write(to: project.appendingPathComponent("lakefile.lean"))
    #expect(
      try lake.built(project, under: scratch()) == [
        "proptastic: Lean's lake isn't installed, so the Lean models in \(project.path) weren't "
          + "built: install elan (https://lean-lang.org/install), which installs the Lean its "
          + "lean-toolchain names. A property that follows one fails until it's built."
      ])
    #expect(lake.found == nil)
    let file = project.appendingPathComponent("lakefile.lean")
    let bin = scratch()
    try Data().write(to: bin.appendingPathComponent("lake"))
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o755], ofItemAtPath: bin.appendingPathComponent("lake").path)
    let found = Lake(["PATH": bin.path])
    #expect(
      refusal { () throws(ModelsFailure) in _ = try found.built(project, under: file) }
        .hasPrefix("proptastic: couldn't make \(file.path)/"))
  }
}
