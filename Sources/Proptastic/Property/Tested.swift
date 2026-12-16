import Testing

/// The test a property runs in, as proptastic names it (the `identity` binding, E2): a Swift
/// Testing test, or under XCTest the method of the case running now.
struct Tested {
  /// The name its random stream is keyed on: the function with its argument labels,
  /// `sortKeepsSize()`, or the XCTest method, `testSortKeepsSize`; never its suite or class, so a
  /// renamed copy draws the same (decision 12).
  let name: String
  let id: Identity
  /// The Swift Testing test, which each try's issue scope is provided for; nil under XCTest.
  let test: Test?
  /// The name its framework shows for it, as the code gives it, `@Test("sorting keeps every
  /// element")`; nil where it gives none, as XCTest never does (decision 180).
  let displayName: String?

  /// A test's id with no source position: its module, then its suites or class and its own name.
  struct Identity: Equatable {
    var moduleName: String
    var nameComponents: [String]
    /// Whether it's an XCTest method, which SwiftPM's `--filter` matches as `Module.Class/method`.
    var isMethod = false
    /// An XCTest method's class as XCTest names it on Apple's platforms, where that isn't
    /// `Module.Class`: a class declared inside another type, `_TtCC6Module5Outer5Inner`, or one
    /// named with `@objc(…)`. XCTest there selects the class by this name alone; nil otherwise.
    var runtimeClass: String?
  }
}

extension Tested {
  /// The Swift Testing test `test`.
  init(_ test: Test) {
    self.init(name: test.name, id: Identity(test.id), test: test, displayName: test.displayName)
  }

  /// The XCTest case `caseName`, `-[SortTests testSortKeepsSize]` on Apple's platforms and
  /// `SortTests.testSortKeepsSize` on Linux, of the class `type` as `String(reflecting:)` writes
  /// it, `Module.SortTests`: the method, `testSortKeepsSize`, in that class of that module. The
  /// class the case's name gives, where it's neither of those, is the one XCTest selects it by.
  init(case caseName: String, of type: String) {
    let method = Self.method(of: caseName)
    let module = type.prefix { $0 != "." }
    let typeName = String(type.dropFirst(module.count + 1))
    let names = [typeName, method]
    var id = Identity(moduleName: String(module), nameComponents: names, isMethod: true)
    id.runtimeClass = Self.printedClass(of: caseName).flatMap { printed in
      printed == type || printed == typeName ? nil : printed
    }
    self.init(name: method, id: id, test: nil, displayName: nil)
  }

  /// The class an XCTest case's name on Apple's platforms says, the first word of
  /// `-[_TtCC6Module5Outer5Inner testIt]`; nil for a name in Linux's form.
  static func printedClass(of caseName: String) -> String? {
    guard caseName.hasPrefix("-["), caseName.hasSuffix("]"),
      let space = caseName.firstIndex(of: " ")
    else { return nil }
    return String(caseName[caseName.index(caseName.startIndex, offsetBy: 2)..<space])
  }

  /// The method an XCTest case's name says: the last word of `-[SortTests testSortKeepsSize]`,
  /// or what follows the last dot of `SortTests.testSortKeepsSize`.
  static func method(of caseName: String) -> String {
    let bare = caseName.hasSuffix("]") ? caseName.dropLast() : Substring(caseName)
    let space = bare.lastIndex { $0 == " " || $0 == "." }
    return String(bare[(space.map(bare.index(after:)) ?? bare.startIndex)...])
  }

  /// The test as a failure's header names it: its name, then the name its framework shows,
  /// quoted and escaped as a Swift string, where the code gives one:
  /// `keepsSize() ("sorting keeps every element")` (decision 180).
  var shown: String {
    name + (displayName.map { shown in " (" + Escaping.quoted(shown) + ")" } ?? "")
  }

  /// The property as events and the commands name it (the `testNames` binding, E36): its suites
  /// from the outermost, joined by `.`, then `/` and its name, `Outer.Inner/keepsSizeDeep()`, or
  /// its name alone in no suite; an XCTest method's class, `Outer.Inner/testKeepsSize`. So two
  /// suites `Inner` in different suites don't share one.
  var property: String {
    let suites = id.nameComponents.dropLast()
    return suites.isEmpty ? name : suites.joined(separator: ".") + "/" + name
  }

  /// The test running now: Swift Testing's, else the XCTest case proptastic's observer saw start;
  /// nil when neither is, as on a thread or in a detached task the test started.
  static var current: Tested? {
    Test.current.map(Tested.init) ?? runningCase
  }
}

extension Tested.Identity {
  /// Swift Testing's id `id`, its source position left out.
  init(_ id: Test.ID) {
    self.init(moduleName: id.moduleName, nameComponents: id.nameComponents)
  }
}
