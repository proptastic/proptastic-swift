import Foundation

extension Property {
  /// Says an outcome of the model the property follows can't come up for what's drawn, and why:
  /// `.unreachable("breach", "these orders are all far below the limit")`. A pass prints the
  /// reason, and the run fails if the outcome comes up after all.
  public func unreachable(_ outcome: String, _ reason: String) -> Self {
    var property = self
    property.unreachable.append(Unreachable(outcome: outcome, reason: reason))
    return property
  }

  /// Runs the property against `model`, in place of `check` (decision 33): each try's values go
  /// to the model, as an array of its draws in a model's JSON (the `modelJson` binding, E15), and
  /// to `answer`, the code's answer, which must be the one the model gives. A try where they
  /// differ fails, shrinking as any failure does, `model <name> said <X>, code said <Y> (outcome
  /// <o>)`. A pass fails too when an outcome the model names never came up and `.unreachable`
  /// doesn't say why, or one it names came up; otherwise it prints what it followed, how often
  /// each outcome came up, and how sure it is. The model runs once for the property's every try;
  /// one that isn't built fails the property, naming how to build it.
  public func follows<Answer: Encodable>(
    _ model: Model, _ answer: @escaping (repeat each Value) throws -> Answer
  ) async where repeat each Value: Encodable {
    let root = Self.root(of: origin)
    await follows(
      reporting: .issues(at: origin), keeping: origin, launch: .current,
      starting: { settings throws(ModelFailure) in
        let models = Model.path(settings.models ?? "models", from: root)
        return try model.started(in: root, models: models)
      }, answer)
  }

  /// `follows`, its reports going through `reporting`, its files kept by `origin`, its settings
  /// read from `launch`, and its model the one `starting` starts under those settings.
  func follows<Answer: Encodable>(
    reporting: Reporting, keeping origin: Origin? = nil, launch: Launch = [:],
    starting: (Settings) throws(ModelFailure) -> ModelSession,
    _ answer: @escaping (repeat each Value) throws -> Answer
  ) async where repeat each Value: Encodable {
    let following: Following
    do throws(ModelFailure) {
      let settings = (try? Settings(environment: launch.environment)) ?? Settings()
      following = try Following(try starting(settings), unreachable: unreachable)
    } catch {
      return reporting.say(error.description)
    }
    defer {
      if let warning = following.session.close() { reporting.warn(warning) }
    }
    let names = names
    // A closure, not a local function: Swift 6.2 can't take a local function over a pack's
    // values as a closure of them.
    let tried: (repeat each Value) throws -> Void = { (value: repeat each Value) in
      var drawn: [any Encodable] = []
      repeat drawn.append(each value)
      let shown = Input(values: drawn, names: names).shown.map(\.flat).joined(separator: ", ")
      try following.tried(drawn, shown: shown) { try answer(repeat each value) }
    }
    await check(reporting: reporting, keeping: origin, launch: launch, following: following, tried)
  }

  /// The package's root, the folder above `origin`'s source file that holds a `Package.swift`;
  /// else the folder the tests run in.
  static func root(of origin: Origin?) -> URL {
    let current = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    return origin.flatMap { origin in Place.package(above: URL(fileURLWithPath: origin.filePath)) }
      ?? current
  }
}
