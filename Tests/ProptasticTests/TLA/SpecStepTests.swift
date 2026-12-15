import Testing

@testable import Proptastic

/// The step `name` drawn with `arguments`, taking nothing.
private func drawn(_ name: String, _ arguments: [Any]) -> SpecStep {
  SpecStep(
    DrawnStep<Int>(
      kind: 0, said: said(name, arguments), taking: .returns { _ in }, name: name,
      arguments: arguments))
}

@Suite struct SpecStepTests {
  @Test func aStepIsNamedAsTheSpecNamesItsAction() throws {
    let step = drawn("reserve", ["A", 2])
    #expect(step.action == "Reserve")
    #expect(step.isLast(try TLA.read(#"<<"Reserve", A, 2>>"#)))
    #expect(!step.isLast(try TLA.read(#"<<"Execute", A, 2>>"#)))
    #expect(!step.isLast(try TLA.read(#"<<"Reserve", A, 3>>"#)))
    #expect(!step.isLast(try TLA.read(#"<<"Reserve", A>>"#)))
    #expect(!step.isLast(try TLA.read("<<>>")))
    #expect(!step.isLast(try TLA.read("{1}")))
    #expect(!step.isLast(nil))
  }

  @Test func aStepWithAnArgumentOfNoPlainKindIsNoStepOfTheSpecs() throws {
    let step = drawn("reserve", ["A", 2.5])
    #expect(step.plain == nil)
    #expect(!step.isLast(try TLA.read(#"<<"Reserve", A, 2>>"#)))
    #expect(drawn("", []).action == "")
    #expect(drawn("tick", []).isLast(try TLA.read(#"<<"Tick">>"#)))
  }

  @Test func aStepsLastIsWrittenAsTLAWithModelValuesBare() {
    #expect(drawn("reserve", ["A", 2]).tla(models: ["A"]) == #"<<"Reserve", A, 2>>"#)
    #expect(drawn("reserve", ["A", 2]).tla(models: []) == #"<<"Reserve", "A", 2>>"#)
    #expect(drawn("reserve", ["A", 2.5]).tla(models: ["A"]) == #"<<"Reserve", "A", 2.5>>"#)
    #expect(drawn("tick", []).tla(models: []) == #"<<"Tick">>"#)
  }

  @Test func aShareIsRoundedHalfUp() {
    #expect(SpecFollowing<Int>.share(0, of: 0) == 0)
    #expect(SpecFollowing<Int>.share(1, of: 2) == 50)
    #expect(SpecFollowing<Int>.share(1, of: 3) == 33)
    #expect(SpecFollowing<Int>.share(2, of: 3) == 67)
    #expect(SpecFollowing<Int>.share(1, of: 200) == 1)
  }

  @Test func howSureCountsAStatefulTestsRuns() {
    #expect(
      HowSure.told(1, of: .runs, pointed: Pointed())
        == "\n  how sure: 0 of 1 run failed, so under 95% of runs drawn this way fail it (95% "
        + "confidence)\n       why: \(HowSure.guide)")
  }
}
