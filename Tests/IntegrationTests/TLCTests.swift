import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticModels

/// The spec fixtures' folder.
private let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent()
  .appendingPathComponent("Fixtures/models/tla")

/// The `JAVA_HOME` whose `java` stands in for TLC's: it runs the script its `-cp` names.
let standIn = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/java")

/// TLC's stand-in: `java` runs `sh` on the lines `body`, written as the jar.
func standingIn(_ body: String) throws -> TLC {
  // Run as an executable, wherever the fixtures were copied to.
  try FileManager.default.setAttributes(
    [.posixPermissions: 0o755], ofItemAtPath: standIn.appendingPathComponent("bin/java").path)
  let jar = scratch().appendingPathComponent("tlc.sh")
  try Data((body + "\n").utf8).write(to: jar)
  return TLC(jar: jar, environment: ["JAVA_HOME": standIn.path])
}

/// Spec Reserve's invariants, checked by `tlc`.
private func reserve(_ tlc: TLC) -> Invariants {
  Invariants(SpecConfig(SpecFiles(name: "Reserve", directory: fixtures)), tlc: tlc, mutant: false)
}

/// A state of spec Reserve's, its position past the limit.
private let past: TLAState = [
  "position": .number("110"), "reserved": .number("0"),
  "status": .map([.init("A", .text("done")), .init("B", .text("new")), .init("C", .text("new"))]),
]

/// The module and config TLC is given for spec Reserve's invariants, on the state `past`.
private let written = #"""
  ---- MODULE ReserveHolds ----
  \* Written by proptastic: spec Reserve's invariants, on the state the code reached.
  EXTENDS Reserve, TLC

  CONSTANTS A, B, C

  HoldsInit ==
    /\ position = 110
    /\ reserved = 0
    /\ status = (A :> "done" @@ B :> "new" @@ C :> "new")
    /\ PrintT(<<"Within", Within>>)
    /\ PrintT(<<"Accounted", Accounted>>)

  HoldsNext == UNCHANGED <<position, reserved, status>>
  ====
  CONSTANTS
      Orders = {A, B, C}
      Quantity = 15
      Start = 80
      Limit = 100
      Crashes = TRUE
      Leases = TRUE

  CONSTANTS
      A = A
      B = B
      C = C
  INIT HoldsInit
  NEXT HoldsNext

  """#

/// Whether the process `process` has ended and been reaped, waiting up to 5 seconds for it.
private func gone(_ process: Int32) -> Bool {
  for _ in 0..<500 {
    if kill(process, 0) == -1 { return true }
    Thread.sleep(forTimeInterval: 0.01)
  }
  return false
}

/// Spec Reserve's variables.
private let variables = ["last", "position", "reserved", "status"]

@Suite struct TLCTests {
  @Test func tlcIsRunOnAModuleWhoseInitialStateIsTheCodesWithTheConfigsConstants() throws {
    let record = scratch()
    try FileManager.default.createDirectory(at: record, withIntermediateDirectories: true)
    let tlc = try standingIn(
      """
      for argument; do last=$argument; done
      echo "$@" > '\(record.path)/arguments'
      cat "$last.tla" "$last.cfg" > '\(record.path)/written'
      echo '<<"Within", FALSE>>'
      echo '<<"Accounted", TRUE>>'
      """)
    let said = reserve(tlc).said(past, variables: variables, last: "<<\"Reserve\", A>>")
    #expect(
      said == [
        "  breaks  invariant Within: position <= Limit, with position = 110, Limit = 100",
        "  keeps   invariant Accounted",
      ])
    try expectRan(tlc, in: record)
  }

  /// That TLC was run as it should be, on the module it should be, from what `java` recorded in
  /// `record`.
  private func expectRan(_ tlc: TLC, in record: URL) throws {
    let read = { (name: String) in
      try String(contentsOf: record.appendingPathComponent(name), encoding: .utf8)
    }
    let arguments = try read("arguments")
    #expect(arguments.hasPrefix("-XX:+UseParallelGC -Djava.io.tmpdir=/"))
    #expect(
      arguments.contains(
        " -DTLA-Library=\(fixtures.path) -cp \(tlc.jar.path) tlc2.TLC -deadlock -workers 1 "
          + "-metadir /"))
    #expect(arguments.hasSuffix("/states -config ReserveHolds.cfg ReserveHolds\n"))
    #expect(
      try read("written") == written)
  }

  @Test func aJobThatCantBeWrittenIsSaidAndItsFolderIsRemoved() throws {
    let tlc = TLC(jar: URL(fileURLWithPath: "/tla2tools.jar"), environment: ["JAVA_HOME": "/no"])
    let temporary = scratch()
    let job = { (module: String, modules: [TLC.Written]) in
      TLC.Job(module: module, modules: modules, config: "")
    }
    let run = { (job: TLC.Job, under: URL) throws(TLCFailure) in
      _ = try tlc.run(job, library: temporary, limit: .seconds(10), under: under)
    }
    #expect(throws: TLCFailure.self) {
      try run(job("M", [TLC.Written(name: "no/M", text: "")]), temporary)
    }
    #expect(throws: TLCFailure.self) { try run(job("no/M", []), temporary) }
    #expect(throws: TLCFailure.self) { try run(job("M", []), temporary) }
    #expect(try FileManager.default.contentsOfDirectory(atPath: temporary.path).isEmpty)
    let file = temporary.appendingPathComponent("file")
    try Data().write(to: file)
    #expect(throws: TLCFailure.self) { try run(job("M", []), file) }
    #expect(throws: TLCFailure.self) {
      try Command(executable: URL(fileURLWithPath: "/bin/sh"), arguments: [], folder: temporary)
        .printed(into: file.appendingPathComponent("out"), limit: .seconds(10))
    }
  }

  @Test func tlcThatCantStartOrSaysNothingIsSaid() throws {
    let nowhere = scratch()
    #expect(
      try #require(
        reserve(TLC(jar: nowhere, environment: ["JAVA_HOME": nowhere.path])).said(
          past, variables: variables, last: ""
        ).first
      )
      .hasPrefix(
        "  invariants Within, Accounted not checked: TLC said couldn't start "
          + nowhere.appendingPathComponent("bin/java").path))
    let quiet = try standingIn("echo 'Error: Unknown module'")
    #expect(
      reserve(quiet).said(past, variables: variables, last: "")
        == ["  invariants Within, Accounted not checked: TLC said Error: Unknown module"])
  }

  @Test func aCommandEndsWithItsCodeAndWhatItPrintedOrIsStoppedPastItsLimit() throws {
    let folder = scratch()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let out = folder.appendingPathComponent("out")
    let shell = URL(fileURLWithPath: "/bin/sh")
    let exited = try Command(
      executable: shell, arguments: ["-c", "echo hi; echo no >&2; exit 3"],
      folder: folder
    ).printed(into: out, limit: .seconds(10))
    #expect(exited.code == 3)
    #expect(exited.output == "hi\nno\n")
    let killed = try Command(executable: shell, arguments: ["-c", "kill -9 $$"], folder: folder)
      .printed(into: out, limit: .seconds(10))
    #expect(killed.code == nil)
    #expect(throws: TLCFailure(reason: "couldn't read what it printed, \(out.path)")) {
      try Command(executable: shell, arguments: ["-c", "rm '\(out.path)'"], folder: folder)
        .printed(into: out, limit: .seconds(10))
    }
  }

  @Test func aCommandPastItsLimitIsKilled() throws {
    let folder = scratch()
    let pid = folder.appendingPathComponent("pid")
    let shell = URL(fileURLWithPath: "/bin/sh")
    #expect(throws: TLCFailure(reason: "nothing in 1s")) {
      try Command(
        executable: shell, arguments: ["-c", "echo $$ > '\(pid.path)'; exec sleep 30"],
        folder: folder
      )
      .printed(into: folder.appendingPathComponent("out"), limit: .seconds(1))
    }
    let process = try #require(
      Int32(try String(contentsOf: pid, encoding: .utf8).trimmingCharacters(in: .newlines)))
    #expect(gone(process))
  }
}
