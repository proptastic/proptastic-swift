/// The lines to and from a model: a process's input and output, or, in proptastic's own tests, a
/// model kept in memory.
protocol ModelLines: AnyObject {
  /// Writes `line` and a line break to the model, or why it couldn't be.
  func send(_ line: String) throws(ModelFailure)
  /// The next line the model wrote, without its line break; nil when it stopped without one.
  func receive() -> String?
  /// Stops the model, once the property is done with it: nil, or a warning when it had to be
  /// killed.
  @discardableResult
  func close() -> String?
}

/// Something wrong with a model, as a property's failure says it: it stopped, said an error or
/// something that isn't an answer, or couldn't be started at all.
struct ModelFailure: Error, Equatable, CustomStringConvertible {
  let description: String
  /// The Lean model whose program couldn't start, when that's what went wrong: the property is
  /// skipped rather than failed where that's on (decision 179).
  var unstarted: UnstartedLean?
}

/// A Lean model whose program couldn't start, as Lean isn't installed or `lake build` hasn't run
/// (decision 179): its name, its program and its Lake project, which a skip names.
struct UnstartedLean: Equatable {
  let name: String
  let program: String
  let project: String

  /// The line a skip of `test` says, naming the model and how to build it.
  func line(skipping test: String) -> String {
    "proptastic: \(test) skipped: couldn't start the Lean model \(name), \(program): run "
      + "`lake build` in \(project), or set \(Setting.modelUnavailableSkip.variable)=off to fail "
      + "instead"
  }
}

/// One of a model's outcomes, as its first line names it, and what it means, if it says.
struct ModelOutcome: Equatable {
  let name: String
  let about: String?
}

/// What a model's first line says: its name, outcomes, what it proved, and its version, if it
/// gives one.
struct Hello: Equatable {
  let name: String
  let outcomes: [ModelOutcome]
  let proved: [String]
  let version: String?

  /// What `line` says, a model's first line, or why it can't be read.
  init(_ line: String) throws(ModelFailure) {
    let hello = try Self.object(line, "first line, naming the model and its outcomes,")
    name = hello["model"]?.text ?? "null"
    outcomes = (hello["outcomes"]?.items ?? []).map { outcome in
      ModelOutcome(name: outcome["name"]?.text ?? "", about: outcome["about"].flatMap(Self.said))
    }
    proved = (hello["proved"]?.items ?? []).map(\.text)
    version = hello["version"].flatMap(Self.said)
  }

  /// The text of a member that's there and isn't `null`.
  private static func said(_ member: ModelJSON) -> String? {
    member == .null ? nil : member.text
  }

  /// `line` read as a JSON object, or that it isn't one, `what` saying which line it was.
  static func object(_ line: String, _ what: String) throws(ModelFailure) -> ModelJSON {
    let read = try? ModelJSON.read(line)
    guard let read, case .object = read else {
      throw ModelFailure(description: "the model's \(what) isn't a JSON object: \(line)")
    }
    return read
  }
}

/// A model's answer to one try: which of its outcomes it is, and what the code should answer.
struct ModelAnswer: Equatable {
  let outcome: String
  let answer: ModelJSON
}

/// A model, started: once for a property's every try. Its kind, `Lean` or `command`, its first
/// line and version, and the lines to and from it.
final class ModelSession {
  let kind: String
  let hello: Hello
  /// Its version: the one its first line gives, else a Lean model's Lake package's or its
  /// sources' hash; none for a command model that gives none (decision 37).
  var version: String?
  private let lines: any ModelLines

  /// The model of `kind` that `lines` reach, its first line read; or why it can't be read.
  init(kind: String, over lines: any ModelLines) throws(ModelFailure) {
    guard let first = lines.receive() else {
      lines.close()
      throw ModelFailure(description: "proptastic: the model stopped without a word")
    }
    do throws(ModelFailure) {
      hello = try Hello(first)
    } catch {
      lines.close()
      throw ModelFailure(description: "proptastic: " + error.description)
    }
    self.kind = kind
    self.lines = lines
    version = hello.version
  }

  /// `model Trading.reserve 0.1.0`: the model, and its version when it has one (decision 37).
  var named: String {
    "model \(hello.name)" + (version.map { version in " " + version } ?? "")
  }

  /// The model's answer for `values`, a try's draws in an array, or what went wrong: the model
  /// said an error, stopped, or said something that isn't an answer.
  func ask(_ values: ModelJSON) throws(ModelFailure) -> ModelAnswer {
    do throws(ModelFailure) {
      try lines.send(values.line)
    } catch {
      throw ModelFailure(description: "the model \(hello.name) stopped (\(error.description))")
    }
    guard let line = lines.receive() else {
      throw ModelFailure(description: "the model \(hello.name) stopped without a word")
    }
    let answer = try Hello.object(line, "an answer")
    if let error = answer["error"] {
      throw ModelFailure(description: "the model \(hello.name) said: \(error.text)")
    }
    return ModelAnswer(outcome: answer["outcome"]?.text ?? "", answer: answer["answer"] ?? .null)
  }

  /// Stops the model: nil, or a warning when it had to be killed.
  @discardableResult
  func close() -> String? {
    lines.close()
  }
}
