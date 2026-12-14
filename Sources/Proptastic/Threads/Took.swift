/// How taking a step on threads went: how the steps one at a time must end too (decision 39).
enum Took: Equatable, Sendable {
  case done
  /// Done, having recorded what it saw with `record(…)`.
  case answer(Answer)
  /// Skipped: its precondition didn't hold, or it called `assume`.
  case skipped
  /// It threw, named by the error's type and its `description` (the `threw` binding, E11): on
  /// threads, an ending like any other, which the steps one at a time must end with too.
  case threw(String)
  /// It recorded an issue, as a failed `#expect` does: the step's own failure.
  case failed(Fault)

  /// How it ended, as an interleaving shows it under the step: `true`, `skipped`, `threw TooMuch:
  /// 60 is too much`; nothing when it was just done, or failed, which the failure says.
  var shown: String? {
    switch self {
    case .done, .failed: nil
    case .answer(let answer): answer.shown
    case .skipped: "skipped"
    case .threw(let error): "threw " + error
    }
  }
}

extension Steps {
  /// Takes `drawn` on `state`, if its precondition allows it, on whichever thread calls it, a slot
  /// open for what it records: how it went. An issue it records is its own failure, as on one
  /// thread, found among the issues the running try has recorded.
  func took(_ drawn: DrawnStep<S>, on state: S) -> Took {
    let tried = Tried.current
    let before = tried.recorded
    let slot = AnswerSlot()
    var thrown: (any Error)?
    let allowed = kinds[drawn.kind].allows(state)
    if allowed {
      var taken = state
      Recording.$slot.withValue(slot) {
        do { try drawn.take(&taken) } catch { thrown = error }
      }
    }
    if let fault = tried.fault(since: before) { return .failed(fault) }
    guard allowed, !(thrown is Discarded) else { return .skipped }
    if let thrown { return .threw("\(type(of: thrown)): \(thrown)") }
    return slot.answer.map(Took.answer) ?? .done
  }

  /// `took`, for a step taken again one at a time, as proptastic does alone: the issues it records
  /// are forgotten once it's seen how it went, so they don't fail the try.
  func alone(_ drawn: DrawnStep<S>, on state: S) -> Took {
    let tried = Tried.current
    let before = tried.recorded
    defer { tried.forget(since: before) }
    return took(drawn, on: state)
  }
}
