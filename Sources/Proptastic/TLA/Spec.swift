import Foundation
import ProptasticModels

/// A TLA+ spec a stateful test follows, made by `spec(…)` (decision 34): every state TLC reached
/// and every step between them, read from its `-dump dot,actionlabels` graph, what the steps' state
/// is in the spec's variables, and whether it's within the constants TLC checked.
public struct Spec<S> {
  let name: String
  /// The graph's path from the package's root, when it isn't where models go.
  let graph: String?
  let variables: (S) throws(NotTLA) -> TLAState
  let within: (S) -> Bool
}

/// A TLA+ spec a stateful test follows, `.follows(spec("Reserve", variables: …, within: …))`, by
/// its name: its state graph is the one TLC dumped beside it, `models/tla/Reserve.dot`
/// (`PROPTASTIC_MODELS` moves the directory), or `graph`, its path from the package's root.
/// `variables` gives the spec's variables the state has, as a struct or a map of their values,
/// written through `Codable` and compared by the spec's own values (the `tlaValues` binding, E30):
/// a TLA+ set with an array holding the same members, each once, in any order; a sequence with an
/// array, in order; a function or a record with an object, its keys compared as their text; a
/// number with a whole number; a string, or a model value the config declares, with a string;
/// `TRUE` and `FALSE` with booleans; and a `TLAValue` as it says. A step's arguments are compared
/// with its `last` each only with its own kind (decision 133), so `"1"` is never `1`. `within` says
/// whether the state is within the constants TLC checked the spec with: a step to one that isn't
/// left the model, and the rest of its run is counted, not checked.
///
/// ```swift
/// struct Counted: Encodable { let i: Int }
/// let counter = steps { 0 }
///   .step("increment") { count in count += 1 }
///   .step("reset") { count in count = 0 }
/// // Spec Counter counts to 8, so a count past it has left the model.
/// await forAll(counter).follows(
///   spec("Counter", variables: { count in Counted(i: count) }, within: { count in count <= 8 }))
/// ```
public func spec<S, Variables: Encodable>(
  _ name: String, graph: String? = nil, variables: @escaping (S) -> Variables,
  within: @escaping (S) -> Bool
) -> Spec<S> {
  Spec(
    name: name, graph: graph,
    variables: { state throws(NotTLA) in try TLA.state(of: variables(state)) }, within: within)
}

extension StatefulProperty {
  /// Says an action of the spec the steps follow can't come up, and why: `.unreachable("Expire",
  /// "no clock here")`. A pass prints the reason, and the run fails if the action comes up after
  /// all.
  public func unreachable(_ action: String, _ reason: String) -> Self {
    var stateful = self
    stateful.unreachable.append(Unreachable(outcome: action, reason: reason))
    return stateful
  }

  /// Runs the steps following `spec`, in place of `check` (decision 34): after every step, the
  /// step taken must reach a state the spec's step for that action and those arguments reaches,
  /// and a step that changes nothing passes only where the spec has no such step. A run that
  /// doesn't follow it fails, shrinking as any failure does, `step N is not one spec <name>
  /// allows: <step>`, then what the spec allowed, what the code did, and what differs. A pass
  /// fails too when an action of the spec never came up and `.unreachable` doesn't say why, or one
  /// it names came up; otherwise it prints what it followed, how often each action came up, and how
  /// sure it is.
  public func follows(_ spec: Spec<S>) async {
    await follows(
      spec, reporting: .issues(at: property.origin), keeping: property.origin,
      launch: .current)
  }

  /// `follows`, its reports going through `reporting`, its files kept by `origin`, its settings
  /// read from `launch`.
  func follows(
    _ spec: Spec<S>, reporting: Reporting, keeping origin: Origin? = nil,
    launch: Launch = [:]
  ) async {
    if let refusal { return reporting.say(refusal) }
    let following: SpecFollowing<S>
    do throws(ModelFailure) {
      let settings = (try? Settings(environment: launch.environment)) ?? Settings()
      let root = Property<Script<S>>.root(of: property.origin)
      following = try spec.following(
        in: root, settings: settings, environment: launch.environment, unreachable: unreachable)
    } catch {
      return reporting.say(error.description)
    }
    var watched = steps
    watched.watching = following.watching
    await property.check(
      reporting: reporting, keeping: origin, launch: launch, following: following
    ) { script in try watched.play(script) }
  }
}

extension Spec {
  /// One property's runs following the spec, its graph read from where `settings` say models are,
  /// or the path from the package's root `root` it was given, its invariants checked by the TLC
  /// they name, run in `environment`; the actions `unreachable` names left out, each with why; or
  /// why it can't be followed.
  func following(
    in root: URL, settings: Settings, environment: [String: String], unreachable: [Unreachable]
  ) throws(ModelFailure) -> SpecFollowing<S> {
    let models = Model.path(settings.models ?? "models", from: root)
    let file =
      graph.map { graph in Model.path(graph, from: root) }
      ?? models.appendingPathComponent("tla/\(name).dot")
    let read = try Graph.read(name, at: file)
    if let unknown = unreachable.first(where: { said in !read.actions.contains(said.outcome) }) {
      throw ModelFailure(
        description: "proptastic: spec \(name) has no action \(unknown.outcome): it has "
          + read.actions.joined(separator: ", "))
    }
    let files = SpecFiles(name: name, directory: file.deletingLastPathComponent())
    let tlc = settings.tlc.map { jar in
      TLC(jar: Model.path(jar, from: root), environment: environment)
    }
    let invariants = Invariants(SpecConfig(files), tlc: tlc, mutant: settings.mutant != nil)
    return SpecFollowing(
      self, graph: read, version: files.version(graph: file), invariants: invariants,
      unreachable: unreachable)
  }
}
