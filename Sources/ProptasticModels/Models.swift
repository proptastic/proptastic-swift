import Foundation

/// Building the models the tests follow, before the tests (the `modelBuild` binding, E31): each spec
/// in `models/tla` with a config of its own name, `<M>.tla` and `<M>.cfg`, model-checked by TLC
/// through the module proptastic's `Followed` writes, its state graph written beside it, `<M>.dot`,
/// to commit; and the Lake project in `models/lean` built, so `lean(…)` has its program.
///
/// SwiftPM has no task to run before the tests, and a build tool plugin runs on every build and
/// mustn't need Java, so these run as a step of their own: `build()` from an executable of the
/// package's own, run before the tests, and `check()` from a test, so `swift test` fails while a
/// graph there isn't the one TLC dumps from its spec. The executable depends on the product
/// `ProptasticModels`, which links neither Testing nor XCTest: on macOS those are Xcode's, and an
/// executable that links them can't start. A test reaches `Models` through `Proptastic`.
///
/// ```swift
/// // Package.swift
/// .executableTarget(
///   name: "Models", dependencies: [.product(name: "ProptasticModels", package: "proptastic")])
///
/// // Sources/Models/main.swift: `swift run Models`, before `swift test`.
/// import Foundation
/// import ProptasticModels
///
/// do {
///   try Models.build()
/// } catch {
///   FileHandle.standardError.write(Data("\(error)\n".utf8))
///   exit(1)
/// }
/// ```
///
/// TLC is the setting `PROPTASTIC_TLC`, the path to TLA+'s `tla2tools.jar`, run with `java` from
/// `JAVA_HOME`, else the `PATH` (the `tlc` binding, E18); Lake is found on the `PATH`, in
/// `$ELAN_HOME/bin` or in `~/.elan/bin`. `PROPTASTIC_MODELS` moves the models' folder.
public enum Models {
  /// Writes each spec's state graph beside it, `models/tla/<M>.dot`, and builds the Lean models in
  /// `models/lean`, printing what it did. A spec with more than 10,000 states gets no graph, and any
  /// there is deleted, as a graph that big isn't worth committing. Without Lake it says how to
  /// install it and builds no Lean model. It throws when `PROPTASTIC_TLC` isn't set and there's a
  /// spec to check, once the Lean models are built, TLC can't check one, or `lake build` fails,
  /// saying what went wrong. The models are those of the package `filePath` is in, and each file
  /// is named from its root.
  public static func build(filePath: String = #filePath) throws {
    // Unbuffered, so what it did comes before what the caller says of a failure on stderr.
    try build(filePath: filePath, ProcessInfo.processInfo.environment) { text in
      FileHandle.standardOutput.write(Data(text.utf8))
    }
  }

  /// `build`, with the settings and the places to look for Lake `environment` gives, printing what
  /// it did through `print`, a line each, before it throws as well.
  static func build(
    filePath: String, _ environment: [String: String], printing print: (String) -> Void
  ) throws(ModelsFailure) {
    do {
      print(lined(try built(filePath: filePath, environment)))
    } catch {
      print(lined(error.said))
      throw error
    }
  }

  /// `lines`, each ended.
  private static func lined(_ lines: [String]) -> String {
    lines.map { line in line + "\n" }.joined()
  }

  /// What `build` does, with the settings and the places to look for Lake `environment` gives:
  /// what it did, a line each.
  static func built(filePath: String, _ environment: [String: String]) throws(ModelsFailure)
    -> [String]
  {
    try ModelsPlace(filePath: filePath, environment).built(lake: Lake(environment))
  }

  /// Checks that each spec's state graph, `models/tla/<M>.dot`, is the one TLC dumps from it now,
  /// and that a spec too big for one has none, so a spec and the graph its tests follow can't drift
  /// apart. It throws when a graph there isn't TLC's, naming it and how to write it again, or when
  /// it can't check. The models are those of the package `filePath` is in, and each file is named
  /// from its root.
  public static func check(filePath: String = #filePath) throws {
    try ModelsPlace(filePath: filePath, ProcessInfo.processInfo.environment).checked()
  }
}

/// Why the models couldn't be built or checked.
struct ModelsFailure: Error, Equatable, CustomStringConvertible {
  let description: String
  /// What was done before it, a line each.
  var said: [String] = []
}

/// Where the models are, and the TLC that checks them.
struct ModelsPlace {
  let models: URL
  let tlc: TLC?
  /// The root of the package the models are in, which a file is named from; nil to name each by
  /// its whole path.
  var root: URL?
  /// Where the work is done, in a folder of its own: the system's temporary folder unless said.
  var temporary = FileManager.default.temporaryDirectory

  /// How long TLC has to check one spec, and Lake to build.
  static let limit = Duration.seconds(600)

  init(models: URL, tlc: TLC?, root: URL? = nil) {
    self.models = models
    self.tlc = tlc
    self.root = root
  }

  /// Where `environment`'s `PROPTASTIC_MODELS` says the models are, else `models`, from the root
  /// of the package `filePath` is in (else the folder it runs in), and the TLC its
  /// `PROPTASTIC_TLC` names.
  init(filePath: String, _ environment: [String: String]) {
    let current = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let root = PackageRoot.above(URL(fileURLWithPath: filePath)) ?? current
    let models = ModelSettings.given(ModelSettings.models, in: environment) ?? "models"
    self.models = PackageRoot.path(models, from: root)
    self.root = root
    tlc = ModelSettings.given(ModelSettings.tlc, in: environment).map { jar in
      TLC(jar: PackageRoot.path(jar, from: root), environment: environment)
    }
  }

  /// The folder of the TLA+ specs.
  var tla: URL { models.appendingPathComponent("tla") }

  /// The specs a stateful test follows: each `<M>.tla` with a `<M>.cfg` beside it, by name, in
  /// order.
  var specs: [String] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: tla.path)) ?? []
    return names.filter { name in name.hasSuffix(".cfg") }.map { name in String(name.dropLast(4)) }
      .filter { spec in FileManager.default.fileExists(atPath: file(spec + ".tla").path) }
      .sorted()
  }

  /// The file `name` among the specs.
  func file(_ name: String) -> URL { tla.appendingPathComponent(name) }

  /// `file` as a line names it: from the package's root when it's in the package, as Java's
  /// `models/tla/BigCounter.tla`; else its whole path.
  func named(_ file: URL) -> String {
    let path = file.standardizedFileURL.path
    guard let root = root?.standardizedFileURL.path else { return path }
    let folder = root.hasSuffix("/") ? root : root + "/"
    return path.hasPrefix(folder) ? String(path.dropFirst(folder.count)) : path
  }

  /// Builds the models, with `lake`: what it did, a line each. Without TLC, the Lean models are
  /// built before it's refused, so a spec to check doesn't keep them from being built.
  func built(lake: Lake) throws(ModelsFailure) -> [String] {
    let specs = self.specs
    if tlc == nil, let spec = specs.first {
      var unchecked = untested(spec)
      unchecked.said = try leanBuilt(lake)
      throw unchecked
    }
    var said: [String] = []
    let work = try self.work()
    defer { work.remove() }
    for spec in specs { said += try written(spec, work.folder.appendingPathComponent(spec)) }
    return said + (try leanBuilt(lake))
  }

  /// The Lean models built with `lake`: what it said.
  private func leanBuilt(_ lake: Lake) throws(ModelsFailure) -> [String] {
    let project = models.appendingPathComponent("lean")
    return try lake.built(project, named: named(project), under: temporary)
  }

  /// Why spec `spec` can't be checked: there's no TLC.
  func untested(_ spec: String) -> ModelsFailure {
    ModelsFailure(
      description: "proptastic: set PROPTASTIC_TLC to TLC's tla2tools.jar, to check "
        + named(file(spec + ".tla")))
  }

  /// Spec `spec`'s graph dumped into `work` and written beside it, or deleted when it has too many
  /// states for one: what was done.
  private func written(_ spec: String, _ work: URL) throws(ModelsFailure) -> [String] {
    let committed = file(spec + ".dot")
    guard let dot = try dumped(spec, into: work) else {
      let deleted = (try? FileManager.default.removeItem(at: committed)) != nil
      return (deleted ? ["proptastic: deleted \(named(committed))"] : []) + [undumped(spec)]
    }
    do {
      try Data(contentsOf: dot).write(to: committed)
    } catch {
      throw ModelsFailure(
        description: "proptastic: couldn't write \(named(committed)): \(error)")
    }
    return ["proptastic: wrote \(named(committed))"]
  }

  /// Why spec `spec` has no graph: more states than a graph worth committing.
  func undumped(_ spec: String) -> String {
    "proptastic: \(named(file(spec + ".tla"))) has more than \(FollowedModule.mostStatesSaid) "
      + "states, too many for a graph worth committing, so none is written: a test follows it by "
      + "TLC traces"
  }

  /// Checks each graph is the one TLC dumps: refused naming those that aren't.
  func checked() throws(ModelsFailure) {
    let work = try self.work()
    defer { work.remove() }
    var drifted: [String] = []
    for spec in specs {
      let committed = file(spec + ".dot")
      let same = try dumped(spec, into: work.folder.appendingPathComponent(spec)).map { dot in
        Self.same(dot, committed)
      }
      if !(same ?? !FileManager.default.fileExists(atPath: committed.path)) {
        drifted.append(named(committed))
      }
    }
    guard !drifted.isEmpty else { return }
    let (are, graphs) = drifted.count == 1 ? ("isn't", "graph") : ("aren't", "graphs")
    throw ModelsFailure(
      description: "proptastic: \(drifted.joined(separator: ", ")) \(are) the \(graphs) TLC dumps "
        + "from the spec: Models.build() writes \(drifted.count == 1 ? "it" : "them") again, to "
        + "commit")
  }

  /// A folder of its own for the work.
  private func work() throws(ModelsFailure) -> Work {
    do {
      return try Work(under: temporary)
    } catch {
      throw ModelsFailure(description: "proptastic: " + error.reason)
    }
  }

  /// Whether `committed` is the graph `dumped`, its lines in any order: a graph has no blank line.
  static func same(_ dumped: URL, _ committed: URL) -> Bool {
    let sorted = { (file: URL) in
      (try? String(contentsOf: file, encoding: .utf8)).map { text in
        text.split(separator: "\n").sorted()
      }
    }
    guard let dumped = sorted(dumped), let committed = sorted(committed) else { return false }
    return dumped == committed
  }
}
