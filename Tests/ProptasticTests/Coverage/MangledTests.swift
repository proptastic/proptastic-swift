import Testing

@testable import Proptastic

@Suite struct MangledTests {
  @Test(arguments: [
    ("$s6Reader5parseySSSays5UInt8VGF", "Reader"),
    ("$s10Proptastic4SeedV5values6UInt64Vvg", "Proptastic"),
    ("$s17InstrumentedTests5parseySSSays5UInt8VGF", "InstrumentedTests"),
    ("$s1A1fyyF", "A"),
  ])
  func aSwiftNamesModuleIsItsFirstIdentifier(symbol: String, module: String) {
    #expect(Mangled.module(of: symbol) == module)
  }

  @Test(arguments: [
    "$ss5printyyypd_SS9separatorSS10terminatortF", "$sSa6appendyyxnF", "$sSo8NSObjectC",
    "_ZN4core3fmt5write17h", "main", "", "$s", "$s6Read", "$s06Reader5parse", "$sX6Reader",
    "s6Reader5parse",
  ])
  func otherNamesHaveNoModuleOfTheirOwn(symbol: String) {
    #expect(Mangled.module(of: symbol) == nil)
  }

  @Test(arguments: [
    "$s10Proptastic4SeedV5values6UInt64Vvg", "$s16ProptasticProbes1fyyF",
    "$s14ProptasticSync5MutexV8withLockyq_q_xzq_YKXEq_YKlF", "$s16ProptasticModels1fyyF",
    "$s6Reader5parseyxxlF10Proptastic4SeedV_Tg5", "10Proptastic",
  ])
  func proptasticsOwnCodeIsToldByItsModules(symbol: String) {
    #expect(Mangled.isProptastics(symbol))
  }

  @Test(arguments: [
    "$s15ProptasticTests1fyyF", "$s6Reader5parseySSSays5UInt8VGF", "$s6Reader110Proptastic1fyyF",
    "Proptastic", "",
  ])
  func otherCodeIsntProptastics(symbol: String) {
    #expect(!Mangled.isProptastics(symbol))
  }

  @Test func aFunctionCountsInACoveredModuleUnlessItsProptastics() {
    let covered: Set = ["Reader", "Proptastic"]
    #expect(Mangled.counts("$s6Reader5parseySSSays5UInt8VGF", covering: covered))
    #expect(!Mangled.counts("$s6Reader5parseyxxlF10Proptastic4SeedV_Tg5", covering: covered))
    #expect(!Mangled.counts("$s10Proptastic4SeedV5values6UInt64Vvg", covering: covered))
    #expect(!Mangled.counts("$s5Other1fyyF", covering: covered))
    #expect(!Mangled.counts("$ss5printyyypd_SS9separatorSS10terminatortF", covering: covered))
    #expect(!Mangled.counts("$s6Reader5parseySSSays5UInt8VGF", covering: []))
  }
}
