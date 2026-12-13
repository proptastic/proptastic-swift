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

  /// A test's id with no source position: its module, then its suites or class and its own name.
  struct Identity: Equatable {
    var moduleName: String
    var nameComponents: [String]
    /// Whether it's an XCTest method, which SwiftPM's `--filter` matches as `Module.Class/method`.
    var isMethod = false
  }
}

extension Tested {
  /// The Swift Testing test `test`.
  init(_ test: Test) {
    self.init(name: test.name, id: Identity(test.id), test: test)
  }

  /// The XCTest case `caseName`, `-[SortTests testSortKeepsSize]` on Apple's platforms and
  /// `SortTests.testSortKeepsSize` on Linux, of the class `type` as `String(reflecting:)` writes
  /// it, `Module.SortTests`: the method, `testSortKeepsSize`, in that class of that module.
  init(case caseName: String, of type: String) {
    let method = Self.method(of: caseName)
    let module = type.prefix { $0 != "." }
    let typeName = type.dropFirst(module.count + 1)
    let names = [String(typeName), method]
    let id = Identity(moduleName: String(module), nameComponents: names, isMethod: true)
    self.init(name: method, id: id, test: nil)
  }

  /// The method an XCTest case's name says: the last word of `-[SortTests testSortKeepsSize]`,
  /// or what follows the last dot of `SortTests.testSortKeepsSize`.
  static func method(of caseName: String) -> String {
    let bare = caseName.hasSuffix("]") ? caseName.dropLast() : Substring(caseName)
    let space = bare.lastIndex { $0 == " " || $0 == "." }
    return String(bare[(space.map(bare.index(after:)) ?? bare.startIndex)...])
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
