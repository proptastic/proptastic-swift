import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticModels

/// The spec fixtures' folder.
private let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent()
  .appendingPathComponent("Fixtures/models/tla")

/// An executable `sh` script `name` in `folder`, its lines `body`.
private func script(_ name: String, in folder: URL, _ body: String) throws -> URL {
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let file = folder.appendingPathComponent(name)
  try Data(("#!/bin/sh\n" + body + "\n").utf8).write(to: file)
  try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
  return file
}

/// TLC whose `java` dumps `dot` as the graph, runs `also`, prints `printed`, and exits with `code`.
private func tlc(
  dumping dot: String?, printing printed: String = "", code: Int = 0, also: String = ""
) throws -> TLC {
  let dump = dot.map { dot in "printf '\(dot)' > \"$out.dot\"" } ?? ""
  return try standingIn(
    """
    take=; for argument; do
      if [ -n "$take" ]; then out=$argument; take=; fi
      [ "$argument" = dot,actionlabels ] && take=1
    done
    \(dump)
    \(also)
    echo '\(printed)'
    exit \(code)
    """)
}

/// The folder whose `lake` stands in for Lake's: it runs `lake.sh` in the folder it's run in.
private let lakeStandIn = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/lake")

/// A models folder of its own holding spec `spec`, as the fixtures have it.
private func counterModels(_ spec: String = "Counter") throws -> URL {
  let models = scratch().appendingPathComponent("models")
  let tla = models.appendingPathComponent("tla")
  try FileManager.default.createDirectory(at: tla, withIntermediateDirectories: true)
  for name in [spec + ".tla", spec + ".cfg"] {
    try FileManager.default.copyItem(
      at: fixtures.appendingPathComponent(name), to: tla.appendingPathComponent(name))
  }
  return models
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

@Suite struct ModelsBuildTests {
  @Test func aSpecsGraphIsWrittenBesideItThenCheckedAgainstWhatTLCDumps() throws {
    let models = try counterModels()
    let dot = models.appendingPathComponent("tla/Counter.dot")
    let place = ModelsPlace(models: models, tlc: try tlc(dumping: "a\\nb\\n"))
    #expect(try place.built(lake: Lake([:])) == ["proptastic: wrote \(dot.path)"])
    #expect(try String(contentsOf: dot, encoding: .utf8) == "a\nb\n")
    #expect(try place.built(lake: Lake([:])) == ["proptastic: wrote \(dot.path)"])
    try place.checked()
    let drifted = ModelsPlace(models: models, tlc: try tlc(dumping: "a\\nc\\n"))
    #expect(
      refusal { () throws(ModelsFailure) in try drifted.checked() }
        == "proptastic: \(dot.path) isn't the graph TLC dumps from the spec: Models.build() writes "
        + "it again, to commit")
  }

  @Test func aSpecTooBigForAGraphHasNoneAndOneThereIsDeleted() throws {
    let models = try counterModels()
    let dot = models.appendingPathComponent("tla/Counter.dot")
    let big = try tlc(dumping: nil, printing: "Error: Invariant FollowedStates is violated.")
    let place = ModelsPlace(models: models, tlc: big)
    try Data("old".utf8).write(to: dot)
    #expect(
      refusal { () throws(ModelsFailure) in try place.checked() }
        == "proptastic: \(dot.path) isn't the graph TLC dumps from the spec: Models.build() writes "
        + "it again, to commit")
    #expect(
      try place.built(lake: Lake([:])) == [
        "proptastic: deleted \(dot.path)", place.undumped("Counter"),
      ])
    #expect(try place.built(lake: Lake([:])) == [place.undumped("Counter")])
    try place.checked()
  }

  @Test func eachSpecsGraphIsCheckedAndThoseThatDriftedAreNamed() throws {
    let models = try counterModels()
    let tla = models.appendingPathComponent("tla")
    for name in ["Other.tla", "Other.cfg"] {
      try FileManager.default.copyItem(
        at: tla.appendingPathComponent("Counter" + name.dropFirst(5)),
        to: tla.appendingPathComponent(name))
    }
    let record = scratch().appendingPathComponent("graph.cfg")
    let place = ModelsPlace(
      models: models, tlc: try tlc(dumping: "a\\n", also: "cat *Graph.cfg > '\(record.path)'"))
    _ = try place.built(lake: Lake([:]))
    #expect(try String(contentsOf: record, encoding: .utf8).hasSuffix("INVARIANT FollowedStates\n"))
    let drifted = ModelsPlace(models: models, tlc: try tlc(dumping: "b\\n"))
    let counter = tla.appendingPathComponent("Counter.dot").path
    let other = tla.appendingPathComponent("Other.dot").path
    #expect(
      refusal { () throws(ModelsFailure) in try drifted.checked() }
        == "proptastic: \(counter), \(other) aren't the graphs TLC dumps from the spec: "
        + "Models.build() writes them again, to commit")
    #expect(
      refusal { () throws(ModelsFailure) in
        _ = try place.dumped("Counter", into: URL(fileURLWithPath: record.path + "/work"))
      }
      .hasPrefix("proptastic: couldn't write "))
  }

  @Test func aModuleOrAGraphThatCantBeWrittenIsSaid() throws {
    let models = try counterModels()
    let tla = models.appendingPathComponent("tla")
    let place = ModelsPlace(models: models, tlc: try tlc(dumping: "a\\n"))
    let blocked = scratch()
    try FileManager.default.createDirectory(
      at: blocked.appendingPathComponent("followed/CounterFollowed.tla"),
      withIntermediateDirectories: true)
    #expect(
      refusal { () throws(ModelsFailure) in _ = try place.dumped("Counter", into: blocked) }
        .hasPrefix("proptastic: couldn't write \(blocked.path)/followed/CounterFollowed.tla"))
    let committed = tla.appendingPathComponent("Counter.dot")
    try FileManager.default.createDirectory(at: committed, withIntermediateDirectories: true)
    #expect(
      refusal { () throws(ModelsFailure) in _ = try place.built(lake: Lake([:])) }
        .hasPrefix("proptastic: couldn't write \(committed.path)"))
  }

  @Test func tlcThatFailsSaysWhy() throws {
    let models = try counterModels()
    let failing = ModelsPlace(models: models, tlc: try tlc(dumping: nil, printing: "oops", code: 2))
    #expect(
      refusal { () throws(ModelsFailure) in _ = try failing.built(lake: Lake([:])) }
        == "proptastic: TLC couldn't check Counter.tla (exit 2), so its graph wasn't dumped:\noops")
    let dumpedButFailed = ModelsPlace(models: models, tlc: try tlc(dumping: "a", code: 2))
    #expect(
      refusal { () throws(ModelsFailure) in try dumpedButFailed.checked() }
        .hasPrefix("proptastic: TLC couldn't check Counter.tla (exit 2)"))
    let silent = ModelsPlace(models: models, tlc: try tlc(dumping: nil))
    #expect(
      refusal { () throws(ModelsFailure) in try silent.checked() }
        == "proptastic: TLC couldn't check Counter.tla (exit 0), so its graph wasn't dumped:\n")
    let nowhere = TLC(
      jar: URL(fileURLWithPath: "/tla2tools.jar"), environment: ["JAVA_HOME": "/no"])
    #expect(
      refusal { () throws(ModelsFailure) in
        _ = try ModelsPlace(models: models, tlc: nowhere).built(lake: Lake([:]))
      }.hasPrefix("proptastic: couldn't start /no/bin/java: "))
  }

  @Test func theLeanModelsAreBuiltByLake() throws {
    let models = scratch()
    let project = models.appendingPathComponent("lean")
    try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    try Data().write(to: project.appendingPathComponent("lakefile.toml"))
    // Run as an executable, wherever the fixtures were copied to.
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o755], ofItemAtPath: lakeStandIn.appendingPathComponent("lake").path)
    let lakeScript = project.appendingPathComponent("lake.sh")
    try Data("echo \"$1 in $(basename \"$PWD\")\"\necho done\n".utf8).write(to: lakeScript)
    let place = ModelsPlace(models: models, tlc: nil)
    #expect(try place.built(lake: Lake(["PATH": lakeStandIn.path])) == ["build in lean", "done"])
    let broken = scratch()
    _ = try script("lake", in: broken, "")
    try Data("#!/nowhere/sh\n".utf8).write(to: broken.appendingPathComponent("lake"))
    #expect(
      refusal { () throws(ModelsFailure) in _ = try place.built(lake: Lake(["PATH": broken.path])) }
        .hasPrefix("proptastic: couldn't start "))
    try Data("echo broken; exit 1\n".utf8).write(to: lakeScript)
    #expect(
      refusal { () throws(ModelsFailure) in
        _ = try place.built(lake: Lake(["PATH": lakeStandIn.path]))
      }
        == "proptastic: lake build failed in \(project.path) (exit 1):\nbroken")
  }

  @Test func withoutTLCTheLeanModelsAreBuiltBeforeItsRefused() throws {
    let models = try counterModels()
    let project = models.appendingPathComponent("lean")
    try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    try Data().write(to: project.appendingPathComponent("lakefile.toml"))
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o755], ofItemAtPath: lakeStandIn.appendingPathComponent("lake").path)
    try Data("echo \"$1 in $(basename \"$PWD\")\"\n".utf8)
      .write(to: project.appendingPathComponent("lake.sh"))
    var place = ModelsPlace(models: models, tlc: nil)
    place.root = models.deletingLastPathComponent()
    #expect(
      failure { () throws(ModelsFailure) in
        _ = try place.built(lake: Lake(["PATH": lakeStandIn.path]))
      }
        == ModelsFailure(
          description: "proptastic: set PROPTASTIC_TLC to TLC's tla2tools.jar, to check "
            + "models/tla/Counter.tla", said: ["build in lean"]))
    try Data("echo broken; exit 1\n".utf8).write(to: project.appendingPathComponent("lake.sh"))
    #expect(
      refusal { () throws(ModelsFailure) in
        _ = try place.built(lake: Lake(["PATH": lakeStandIn.path]))
      } == "proptastic: lake build failed in models/lean (exit 1):\nbroken")
  }

  @Test func eachFileIsNamedFromThePackagesRoot() throws {
    let models = try counterModels()
    var place = ModelsPlace(models: models, tlc: try tlc(dumping: "a\\n"))
    place.root = models.deletingLastPathComponent()
    #expect(try place.built(lake: Lake([:])) == ["proptastic: wrote models/tla/Counter.dot"])
    let drifted = ModelsPlace(
      models: models, tlc: try tlc(dumping: "b\\n"), root: models.deletingLastPathComponent())
    #expect(
      refusal { () throws(ModelsFailure) in try drifted.checked() }
        == "proptastic: models/tla/Counter.dot isn't the graph TLC dumps from the spec: "
        + "Models.build() writes it again, to commit")
    let big = try tlc(dumping: nil, printing: "Error: Invariant FollowedStates is violated.")
    place = ModelsPlace(models: models, tlc: big, root: models.deletingLastPathComponent())
    #expect(
      try place.built(lake: Lake([:])) == [
        "proptastic: deleted models/tla/Counter.dot",
        "proptastic: models/tla/Counter.tla has more than 10,000 states, too many for a graph "
          + "worth committing, so none is written: a test follows it by TLC traces",
      ])
  }

  @Test func aProcessEndedByASignalHasNoExitCode() throws {
    let models = try counterModels()
    let killed = try tlc(dumping: nil, also: "echo killed; kill -KILL $$")
    #expect(
      refusal { () throws(ModelsFailure) in
        _ = try ModelsPlace(models: models, tlc: killed).built(lake: Lake([:]))
      }
        == "proptastic: TLC couldn't check Counter.tla (exit none), so its graph wasn't dumped:\n"
        + "killed")
    let lean = scratch()
    let project = lean.appendingPathComponent("lean")
    try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    try Data().write(to: project.appendingPathComponent("lakefile.toml"))
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o755], ofItemAtPath: lakeStandIn.appendingPathComponent("lake").path)
    try Data("echo killed; kill -KILL $$\n".utf8).write(
      to: project.appendingPathComponent("lake.sh"))
    #expect(
      refusal { () throws(ModelsFailure) in
        _ = try ModelsPlace(models: lean, tlc: nil).built(lake: Lake(["PATH": lakeStandIn.path]))
      }
        == "proptastic: lake build failed in \(project.path) (exit none):\nkilled")
  }

  @Test(.enabled(if: tlcRuns, "PROPTASTIC_TEST_TLC names no TLC: sh scripts/tlc.sh <folder>"))
  func tlcDumpsTheGraphTheFixturesHold() throws {
    let tlc = try #require(testTLC, "CI gives PROPTASTIC_TEST_TLC")
    let models = try counterModels()
    let place = ModelsPlace(models: models, tlc: tlc)
    _ = try place.built(lake: Lake([:]))
    #expect(
      ModelsPlace.same(
        models.appendingPathComponent("tla/Counter.dot"),
        fixtures.appendingPathComponent("Counter.dot")))
    try place.checked()
    let big = ModelsPlace(models: try counterModels("BigCounter"), tlc: tlc)
    #expect(try big.built(lake: Lake([:])) == [big.undumped("BigCounter")])
  }
}
