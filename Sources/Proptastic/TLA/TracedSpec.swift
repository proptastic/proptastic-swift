import Foundation
import ProptasticModels

/// A spec with no graph beside it, whose steps TLC judges (decision 110): its config, the module
/// `FollowedModule` writes for it, its variables, and the operators that start and step it.
struct TracedSpec: Sendable {
  let config: SpecConfig
  let followed: FollowedModule
  /// The spec's variables, `last` left out.
  let variables: [String]
  /// The operators its followed module's config names: `FollowedInit` and `FollowedNext`.
  let initial: String
  let next: String

  /// Spec `files`, its module `module` and its config; or why it can't be followed.
  init(_ files: SpecFiles, module: String) throws(ModelFailure) {
    config = SpecConfig(files)
    do throws(NotFollowable) {
      followed = try FollowedModule(spec: module, config: config.config)
      initial = try followed.configured("INIT")
      next = try followed.configured("NEXT")
    } catch {
      throw ModelFailure(
        description: "proptastic: \(files.module.path) can't be followed: \(error.reason)")
    }
    variables = config.variables.filter { variable in variable != "last" }
  }

  /// The header of a module proptastic writes, `name`, saying what it's `for`: its name, what it
  /// extends, and its model values and variable.
  func header(_ name: String, for purpose: String) -> String {
    let models = config.modelValues
    let constants = models.isEmpty ? "" : "CONSTANTS \(models.joined(separator: ", "))\n\n"
    return "---- MODULE \(name) ----\n\\* Written by proptastic: \(purpose)\nEXTENDS "
      + "\(followed.name), TLC\n\n" + constants + "VARIABLE traced\n\n"
  }

  /// The job TLC runs on the module `name`, `text`, beside the followed module, at the config's
  /// constants.
  func job(_ name: String, _ text: String) -> TLC.Job {
    TLC.Job(
      module: name,
      modules: [
        TLC.Written(name: followed.name, text: followed.module),
        TLC.Written(name: name, text: text),
      ],
      config: config.constantsConfig + "INIT TracedInit\nNEXT TracedNext\n")
  }

  /// `[position |-> 80, status |-> (A :> "new")]`: a state, every spec variable given.
  func record(_ state: TLAState) throws(NotTLA) -> String {
    var fields: [String] = []
    for variable in variables {
      if let value = state[variable] {
        fields.append("\(variable) |-> \(try value.written(models: config.modelValues))")
      }
    }
    return "[" + fields.joined(separator: ", ") + "]"
  }

  /// Whether TLC finished, having printed what it was asked: refused with TLC's error, or
  /// `otherwise`, when it didn't.
  static func finished(_ printed: String, otherwise: String) throws(TLCFailure) {
    guard printed.contains("Model checking completed. No error has been found.") else {
      throw TLCFailure(reason: TLC.error(printed, otherwise: otherwise))
    }
  }
}
