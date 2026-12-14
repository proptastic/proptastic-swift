import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticModels

/// The package's root, where the fixtures are.
private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

/// The spec fixtures' folder.
private let fixtures = root.appendingPathComponent("Fixtures/models/tla")

/// A graph's states, `last` first, and its edges.
private let small = #"""
  1 [label="/\\ last = <<\"Init\">>\n/\\ i = 0",style = filled]
  1 -> 2 [label="FollowedNext",color="black"];
  2 [label="/\\ last = <<\"Up\", 1>>\n/\\ i = 1"];
  1 -> 2 [label="FollowedNext"];
  2 -> 3 [label="Down"];
  3 [label="/\\ i = 0\n/\\ last = <<>>"];
  -4 [label="/\\ last = <<\"Init\">>\n/\\ i = 0",style = filled]
  -4 [label="/\\ last = <<\"Init\">>\n/\\ i = 0",style = filled]
  """#

@Suite struct GraphTests {
  @Test func aGraphIsItsStatesTheInitialOnesAndEachActionsEdges() throws {
    let graph = try Graph.of("Small", small.replacing("\n", with: "\r\n"))
    #expect(graph.states["1"] == ["last": .seq([.text("Init")]), "i": .number("0")])
    #expect(graph.initial == ["1", "-4"])
    #expect(graph.next[Graph.Taking(from: "1", action: "Up")] == ["2"])
    #expect(graph.next[Graph.Taking(from: "2", action: "Down")] == ["3"])
    #expect(graph.actions == ["Up", "Down"])
    #expect(graph.edges == 3)
    #expect(graph.variables == ["i", "last"])
    #expect(Graph().variables.isEmpty)
  }

  @Test func whatIsntAStateOrAnEdgeIsLeftOut() throws {
    let graph = try Graph.of(
      "Small",
      """
      strict digraph DiskGraph {
      x [label="/\\\\ last = <<>>"]
      1 [label="/\\\\ last = <<>>
      1 -> y [label="Up"];
      y -> 1 [label="Up"];
      1 -> 1 [label="Up down"];
      1 -> 1 [label=""];
      1 -> 1
      1 [label="/\\\\ last = <<>>\\n/\\\\ nothing\\n/\\\\ a-b = 1\\n/\\\\  = 2"]
      }
      """)
    #expect(Array(graph.states.keys) == ["1"])
    #expect(graph.states["1"] == ["last": .seq([])])
    #expect(graph.edges == 0)
    #expect(graph.initial.isEmpty)
  }

  @Test func aLabelsEscapesAreUndone() {
    #expect(Graph.unescaped(#"a\\b\nc\"d\"#) == "a\\b\nc\"d\\")
    #expect(Graph.unescaped(#"\\\\"#) == "\\\\")
  }

  @Test func aGraphWithoutLastOrWithAValueThatCantBeReadIsRefused() {
    #expect(
      throws: ModelFailure(
        description: "proptastic: spec Small's graph has no `last` history variable, which says "
          + "which step each edge is: dump it from the module Models.build() writes, which adds "
          + "it, or a step the code silently drops would pass, as every spec allows a step that "
          + "changes nothing")
    ) {
      try Graph.of(
        "Small", #"1 [label="/\\ i = 0",style = filled]"# + "\n" + #"2 [label="/\\ last = <<>>"]"#)
    }
    #expect(
      throws: ModelFailure(
        description: "proptastic: spec Small's graph: not a TLA+ value: expected a value at 2 of <<"
      )
    ) {
      try Graph.of("Small", #"1 [label="/\\ last = <<"]"#)
    }
  }

  @Test func aSpecsVersionIsItsOwnElseAHashOfItsSources() throws {
    let counter = SpecFiles(name: "Counter", directory: fixtures)
    let dot = fixtures.appendingPathComponent("Counter.dot")
    #expect(counter.version(graph: dot) == "sha256:989bea44")
    let reserve = SpecFiles(name: "Reserve", directory: fixtures)
    #expect(reserve.version(graph: dot) == "1")
    #expect(reserve.modules.map(\.lastPathComponent) == ["Reserve.tla", "Desk.tla"])
    let elsewhere = SpecFiles(name: "Counter", directory: root)
    #expect(elsewhere.version(graph: dot).hasPrefix("graph sha256:"))
    #expect(elsewhere.modules.isEmpty)
  }

  @Test func aVersionLineIsOneWordAndAModuleExtendsOnlyWithAWord() throws {
    let folder = scratch()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let write = { (name: String, text: String) in
      try Data(text.utf8).write(to: folder.appendingPathComponent(name))
    }
    try write("A.tla", "EXTENDS B, Naturals\n\\* version: two words\n\\* version: \n")
    try write("B.tla", "EXTENDSC\nEXTENDS A\n")
    try write("C.tla", "")
    let files = SpecFiles(name: "A", directory: folder)
    #expect(files.modules.map(\.lastPathComponent) == ["A.tla", "B.tla"])
    #expect(files.version(graph: folder).hasPrefix("sha256:"))
    try write("A.tla", "\\* version: 2.0 \nEXTENDS \n")
    #expect(files.version(graph: folder) == "2.0")
    try write("C.tla", "EXTENDS D\n")
    try write("D.tla", "EXTENDS C\n")
    try write("E.tla", "EXTENDS")
    #expect(SpecFiles(name: "E", directory: folder).modules.count == 1)
    let cycle = SpecFiles(name: "C", directory: folder)
    #expect(cycle.modules.map(\.lastPathComponent) == ["C.tla", "D.tla"])
    try write("Bad.dot", #"1 [label="/\\ i = 0"]"#)
    #expect(throws: ModelFailure.self) {
      try Graph.read("Bad", at: folder.appendingPathComponent("Bad.dot"))
    }
    #expect(files.modules.map(\.lastPathComponent) == ["A.tla"])
  }

  @Test func wordsStartWithALetterOrAnUnderscore() {
    #expect(ProptasticModels.Words.words("A, b_1 \\in 2x _c é") == ["A", "b_1", "in", "_c", "é"])
  }
}
