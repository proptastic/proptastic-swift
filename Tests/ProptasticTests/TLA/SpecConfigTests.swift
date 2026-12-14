import Foundation
import Testing

@testable import Proptastic

/// The spec fixtures' folder.
private let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
  .appendingPathComponent("Fixtures/models/tla")

/// Spec `name`'s config, its files written into a folder of their own: `config`, and each module.
private func configured(_ name: String, config: String?, modules: [String: String]) throws
  -> SpecConfig
{
  let folder = scratch()
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  if let config { try Data(config.utf8).write(to: folder.appendingPathComponent(name + ".cfg")) }
  for (module, text) in modules {
    try Data(text.utf8).write(to: folder.appendingPathComponent(module + ".tla"))
  }
  return SpecConfig(SpecFiles(name: name, directory: folder))
}

@Suite struct SpecConfigTests {
  @Test func aConfigSaysItsConstantsTheirModelValuesAndItsInvariants() throws {
    let reserve = SpecConfig(SpecFiles(name: "Reserve", directory: fixtures))
    #expect(reserve.invariants == ["Within", "Accounted"])
    #expect(
      reserve.values.map { "\($0.name) = \($0.value)" } == [
        "Orders = {A, B, C}", "Quantity = 15", "Start = 80", "Limit = 100", "Crashes = TRUE",
        "Leases = TRUE",
      ])
    #expect(reserve.modelValues == ["A", "B", "C"])
    #expect(reserve.variables == ["reserved", "position", "status"])
    #expect(reserve.sources.contains("Within == position <= Limit"))
    #expect(!reserve.sources.contains("version"))
  }

  @Test func aConfigGivesItsConstantsAndModelValuesToAModuleOfProptastics() {
    let reserve = SpecConfig(SpecFiles(name: "Reserve", directory: fixtures))
    #expect(
      reserve.constantsConfig == """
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

        """)
  }

  @Test func aSpecWithoutAConfigOrAModuleHasNothingDeclared() throws {
    let none = try configured("A", config: nil, modules: ["A": "VARIABLE x"])
    #expect(none.config.isEmpty)
    #expect(none.sources.isEmpty)
    #expect(none.constantsConfig.isEmpty)
    let alone = try configured("A", config: "INVARIANT I", modules: [:])
    #expect(alone.invariants.isEmpty)
  }

  @Test func theConfigsSectionsAreReadAsTLCReadsThem() throws {
    let config = try configured(
      "A",
      config: """
        \\* CONSTANT Hidden = 1
        CONSTANT Limit = 100 (* Limit = 7 *) Set = {x, y
        z} Limit = 5 Gap = } {x} = 3 Off = FALSE Odd = a{b}
        INVARIANTS One Two INVARIANT Three
        INIT Init NEXT Next
        CONSTANTS Open = {q
        """,
      modules: ["A": "VARIABLES a,\n  b, c\nVARIABLE d e\nVARIABLE a"])
    #expect(config.invariants == ["One", "Two", "Three"])
    #expect(
      config.values.map { "\($0.name) = \($0.value)" } == [
        "Set = {x, y z}", "Limit = 5", "Off = FALSE", "Odd = a", "Open = {q",
      ])
    #expect(config.modelValues == ["x", "y", "z", "a", "q"])
    #expect(config.variables == ["a", "b", "c", "d"])
  }

  @Test func commentsAreTakenOut() {
    #expect(SpecConfig.uncommented("a (* b *) c \\* d\ne") == "a   c \ne")
    #expect(SpecConfig.uncommented("a \\* (* b\nc *) d") == "a \nc *) d")
    #expect(SpecConfig.uncommented("a (* b") == "a  ")
    #expect(SpecConfig.uncommented("a \\* b") == "a ")
  }
}
