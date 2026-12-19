import Foundation

extension Property {
  /// Says an outcome of the model the property follows can't come up for what's drawn, and why:
  /// `.unreachable("breach", "these orders are all far below the limit")`. A pass prints the
  /// reason, and the run fails if the outcome comes up after all.
  ///
  /// ```swift
  /// // The leap-year rule by its four cases, a program of the package's own that speaks the model
  /// // protocol: no year this century is a century.
  /// let rule = command(".build/debug/leap-model", "cases")
  /// let thisCentury = integers(UInt32.self).atLeast(2001).atMost(2099)
  /// await forAll(thisCentury)
  ///   .unreachable("century", "no year from 2001 to 2099 is a multiple of 100")
  ///   .unreachable("every-400th", "nor of 400")
  ///   .follows(rule) { year in year % 4 == 0 }
  /// ```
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
  /// each outcome came up, and how sure it is. The model runs once for the property's every try.
  /// A `lean(…)` model whose program can't start, as Lean isn't installed or `lake build` hasn't
  /// run, skips the test, with a line naming the model and how to build it: it's cancelled under
  /// Swift Testing from Swift 6.3, and a known issue on 6.2 (decision 179, E35). Under `CI`, or
  /// where `PROPTASTIC_MODEL_UNAVAILABLE_SKIP=off`, it fails the property, as any other model that
  /// can't start does.
  ///
  /// ```swift
  /// // The leap-year rule, a program of the package's own that speaks the model protocol, and a
  /// // calendar's answer for each year.
  /// let rule = command(".build/debug/leap-model")
  /// var gregorian = Calendar(identifier: .gregorian)
  /// gregorian.timeZone = .gmt
  /// let calendar = gregorian
  /// await forAll(integers(UInt32.self).atLeast(1600).atMost(3_000)).follows(rule) { year in
  ///   let leapDay = DateComponents(year: Int(year), month: 2, day: 29)
  ///   return leapDay.isValidDate(in: calendar)
  /// }
  /// ```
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
    let settings: Settings
    do {
      settings = try Settings(environment: launch.environment)
    } catch {
      return reporting.say(error.description)
    }
    let following: Following
    do throws(ModelFailure) {
      following = try Following(try starting(settings), unreachable: unreachable)
    } catch {
      return Self.unfollowed(error, skipping: settings.modelUnavailableSkips, reporting)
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

  /// Says why a model couldn't be followed: a Lean model that couldn't start skips the running
  /// test where `skipping` and there is one, making no tries and writing no event (decision 179);
  /// anything else fails the property.
  static func unfollowed(_ failure: ModelFailure, skipping: Bool, _ reporting: Reporting) {
    guard let unstarted = failure.unstarted, skipping, let tested = Tested.current else {
      return reporting.say(failure.description)
    }
    reporting.skip(unstarted.line(skipping: tested.name))
  }

  /// The package's root, the folder above `origin`'s source file that holds a `Package.swift`;
  /// else the folder the tests run in.
  static func root(of origin: Origin?) -> URL {
    let current = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    return origin.flatMap { origin in Place.package(above: URL(fileURLWithPath: origin.filePath)) }
      ?? current
  }
}
