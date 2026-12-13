import Testing

@testable import Proptastic

@Suite struct NamesTests {
  @Test func aNameKeepsOnlySafeCharactersAndAddsTheHash() {
    #expect(Names.name("com.example.A#b(int)") == "com.example.A_b_int_-5561a283")
    #expect(Names.name("az.AZ_09-x") == "az.AZ_09-x-" + SHA256.hex("az.AZ_09-x", digits: 8))
    #expect(Names.name("ü").hasPrefix("_-"))
    #expect(Names.name("").hasPrefix("_-"))
    #expect(Names.name("@[`{/:").hasPrefix("______-"))
  }

  @Test(arguments: [
    (".config", "_.config-"), ("-rf", "_-rf-"), ("con.Device", "_con.Device-"), ("LPT9", "_LPT9-"),
    ("com0.x", "_com0.x-"), ("prn", "_prn-"), ("Aux.y", "_Aux.y-"), ("NUL", "_NUL-"),
    ("COM10", "COM10-"), ("CONSOLE", "CONSOLE-"), ("COMx", "COMx-"), ("LPT", "LPT-"),
    ("a.config", "a.config-"), ("x-rf", "x-rf-"), ("ACOM1", "ACOM1-"),
  ])
  func aNameIsNeverHiddenAnOptionOrADevice(id: String, readable: String) {
    #expect(Names.name(id).hasPrefix(readable))
    #expect(Names.name(id).count == readable.count + 8)
  }

  @Test func aLongIDKeepsItsEnd() {
    let id = "com.example.\(String(repeating: "a", count: 200)).SettlementTest#settles()"
    let named = Names.name(id)
    #expect(named.hasPrefix(String(repeating: "a", count: 55) + ".SettlementTest_settles__-"))
    #expect(named.count == 80 + 9)
    #expect(Names.name(String(repeating: "b", count: 80)).count == 80 + 9)
  }

  @Test func namesDifferWhereIDsDoEvenIgnoringCase() {
    #expect(Names.name("Foo#a b()") != Names.name("Foo#a_b()"))
    #expect(
      Names.name("com.example.Foo#check()").lowercased()
        != Names.name("com.example.foo#check()").lowercased())
  }

  @Test func anIDIsACAndEightLowerCaseHexDigits() {
    #expect(Names.isCounterexampleID("c4f1a2b9e"))
    #expect(Names.isCounterexampleID("c01234567"))
    #expect(Names.isCounterexampleID("c89abcdef"))
    for word in [
      "c4F1A2B9E", "m4f1a2b9e", "d4f1a2b9e", "c4f1a2b9", "c4f1a2b9e0", "", "c4f1a2b9g", "c4f1a2b9/",
    ] {
      #expect(!Names.isCounterexampleID(Substring(word)), "\(word)")
    }
  }

  @Test func theIDHashesThePropertyALineFeedAndTheChoices() {
    // As the Java library worked it out for a counterexample it saved.
    #expect(
      Names.counterexampleID(of: "com.example.SortProperties#smallNumbersOnly()", "199/4294967295")
        == "cd0f159a6")
    #expect(Names.isCounterexampleID(Substring(Names.counterexampleID(of: "", ""))))
  }

  @Test func aFingerprintHashesTheShapeAfterTheFormat() {
    #expect(
      Names.fingerprint("vecs(u8)")
        == SHA256.hex("proptastic.domains/v1 vecs(u8)", digits: 16))
    #expect(Names.fingerprint("vecs(u8)").count == 16)
  }
}
