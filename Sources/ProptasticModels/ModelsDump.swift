import Foundation

extension ModelsPlace {
  /// Dumps spec `spec`'s state graph into `work`: the module `Followed` adds `last` to, and the one
  /// TLC dumps the graph from, then TLC with `-deadlock`, as a test follows a spec, so a state with
  /// no step out is only the end of a run. The graph, `work/<spec>.dot`; nil when the spec has more
  /// than 10,000 states, where TLC stops.
  func dumped(_ spec: String, into work: URL) throws(ModelsFailure) -> URL? {
    guard let tlc else {
      throw ModelsFailure(
        description: "proptastic: set PROPTASTIC_TLC to TLC's tla2tools.jar, to check "
          + file(spec + ".tla").path)
    }
    let read = { (name: String) throws(ModelsFailure) -> String in
      do {
        return try String(contentsOf: file(name), encoding: .utf8)
      } catch {
        throw ModelsFailure(description: "proptastic: couldn't read \(file(name).path): \(error)")
      }
    }
    let followed: FollowedModule
    do {
      followed = try FollowedModule(spec: try read(spec + ".tla"), config: try read(spec + ".cfg"))
    } catch let refused as NotFollowable {
      throw ModelsFailure(
        description: "proptastic: \(file(spec).path).tla can't be followed: \(refused.reason)")
    } catch {
      throw error as? ModelsFailure ?? ModelsFailure(description: String(describing: error))
    }
    return try dump(spec, [followed, followed.graph], tlc, into: work)
  }

  /// Dumps spec `spec`'s graph into `work` from `modules`, the module `Followed` wrote for it and
  /// the one TLC dumps the graph from, with `tlc`: the graph, `work/<spec>.dot`; nil when TLC
  /// stopped at the most states a graph is dumped with.
  private func dump(_ spec: String, _ modules: [FollowedModule], _ tlc: TLC, into work: URL)
    throws(ModelsFailure) -> URL?
  {
    let written = work.appendingPathComponent("followed")
    try write(modules, into: written)
    let arguments = [
      TLC.temporary(work), "-DTLA-Library=" + tla.path, "-cp", tlc.jar.path, "tlc2.TLC",
      "-deadlock", "-workers", "1", "-fp", "1", "-metadir",
      work.appendingPathComponent("states").path, "-config", modules[1].name + ".cfg", "-dump",
      "dot,actionlabels", work.appendingPathComponent(spec).path, modules[1].name,
    ]
    let ended: Command.Ended
    do {
      ended = try Command(executable: tlc.java, arguments: arguments, folder: written)
        .printed(into: work.appendingPathComponent("tlc.out"), limit: Self.limit)
    } catch {
      throw ModelsFailure(description: "proptastic: " + error.reason)
    }
    if ended.output.contains("Invariant FollowedStates is violated") { return nil }
    let dot = work.appendingPathComponent(spec + ".dot")
    guard ended.code == 0, FileManager.default.fileExists(atPath: dot.path) else {
      throw ModelsFailure(
        description: "proptastic: TLC couldn't check \(spec).tla (exit "
          + "\(ended.code.map(String.init) ?? "none")), so its graph wasn't dumped:\n"
          + ended.output.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    return dot
  }

  /// Writes each module and its config into `folder`.
  private func write(_ modules: [FollowedModule], into folder: URL) throws(ModelsFailure) {
    for module in modules {
      for (suffix, text) in [(".tla", module.module), (".cfg", module.config)] {
        let file = folder.appendingPathComponent(module.name + suffix)
        do {
          try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
          try Data(text.utf8).write(to: file)
        } catch {
          throw ModelsFailure(description: "proptastic: couldn't write \(file.path): \(error)")
        }
      }
    }
  }
}

/// Lean's Lake, where elan installs it: the places to look for it.
struct Lake {
  let places: [URL]

  /// The places `environment`'s `PATH`, `ELAN_HOME` and home say: each on the `PATH`, then
  /// `ELAN_HOME`'s `bin`, else `~/.elan/bin`.
  init(_ environment: [String: String]) {
    var places = (environment["PATH"] ?? "").split(separator: ":").map { place in
      URL(fileURLWithPath: String(place))
    }
    let elan = environment["ELAN_HOME"].flatMap { elan in elan.isEmpty ? nil : elan }
    let home = environment["HOME"] ?? environment["USERPROFILE"]
    if let folder = elan ?? home.map({ home in home + "/.elan" }) {
      places.append(URL(fileURLWithPath: folder).appendingPathComponent("bin"))
    }
    self.places = places
  }

  /// The first `lake` in its places.
  var found: URL? {
    places.lazy.flatMap { place in
      ["lake", "lake.exe"].map { name in place.appendingPathComponent(name) }
    }.first { lake in FileManager.default.isExecutableFile(atPath: lake.path) }
  }

  /// `lake build` in `project` when it's a Lake project: what it said. Without Lake, how to install
  /// it; refused when the build fails.
  func built(_ project: URL, under temporary: URL) throws(ModelsFailure) -> [String] {
    let lakefile = ["lakefile.toml", "lakefile.lean"].contains { name in
      FileManager.default.fileExists(atPath: project.appendingPathComponent(name).path)
    }
    guard lakefile else { return [] }
    guard let lake = found else {
      return [
        "proptastic: Lean's lake isn't installed, so the Lean models in \(project.path) weren't "
          + "built: install elan (https://lean-lang.org/install), which installs the Lean its "
          + "lean-toolchain names. A property that follows one fails until it's built."
      ]
    }
    let ended = try Self.build(project, with: lake, under: temporary)
    guard ended.code == 0 else {
      throw ModelsFailure(
        description: "proptastic: lake build failed in \(project.path) (exit "
          + "\(ended.code.map(String.init) ?? "none")):\n"
          + ended.output.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    return ended.output.split(separator: "\n").map(String.init)
  }

  /// `lake build` run in `project` by `lake`, its output kept in a folder of its own under
  /// `temporary`: how it ended, or why it couldn't start.
  private static func build(_ project: URL, with lake: URL, under temporary: URL)
    throws(ModelsFailure) -> Command.Ended
  {
    do {
      let work = try Work(under: temporary)
      defer { work.remove() }
      return try Command(executable: lake, arguments: ["build"], folder: project)
        .printed(into: work.folder.appendingPathComponent("lake.out"), limit: ModelsPlace.limit)
    } catch {
      throw ModelsFailure(description: "proptastic: " + error.reason)
    }
  }
}
