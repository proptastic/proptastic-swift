import Synchronization

// The standard library's arithmetic and logic on an atomic, each one point on a schedule before
// it, named by its verb and where it's called: `paused before it adds at Bank/Counter.swift:12`.
// Each is done under the atomic's lock, as all its operations are.

extension Atomic where Value: FixedWidthInteger {
  /// Adds `operand`, wrapping on overflow: what it held, and holds now. `adds` on a schedule.
  @discardableResult
  public borrowing func wrappingAdd(
    _ operand: Value, ordering: AtomicUpdateOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (oldValue: Value, newValue: Value) {
    update("adds", at: Place(fileID: fileID, line: line)) { held in
      held &+ operand
    }
  }

  /// Subtracts `operand`, wrapping on overflow: what it held, and holds now. `subtracts` on a
  /// schedule.
  @discardableResult
  public borrowing func wrappingSubtract(
    _ operand: Value, ordering: AtomicUpdateOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (oldValue: Value, newValue: Value) {
    update("subtracts", at: Place(fileID: fileID, line: line)) { held in
      held &- operand
    }
  }

  /// Adds `operand`, trapping on overflow: what it held, and holds now. `adds` on a schedule.
  @discardableResult
  public borrowing func add(
    _ operand: Value, ordering: AtomicUpdateOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (oldValue: Value, newValue: Value) {
    update("adds", at: Place(fileID: fileID, line: line)) { held in
      held + operand
    }
  }

  /// Subtracts `operand`, trapping on overflow: what it held, and holds now. `subtracts` on a
  /// schedule.
  @discardableResult
  public borrowing func subtract(
    _ operand: Value, ordering: AtomicUpdateOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (oldValue: Value, newValue: Value) {
    update("subtracts", at: Place(fileID: fileID, line: line)) { held in
      held - operand
    }
  }

  /// Keeps the bits it shares with `operand`: what it held, and holds now. `ands` on a schedule.
  @discardableResult
  public borrowing func bitwiseAnd(
    _ operand: Value, ordering: AtomicUpdateOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (oldValue: Value, newValue: Value) {
    update("ands", at: Place(fileID: fileID, line: line)) { held in
      held & operand
    }
  }

  /// Sets the bits of `operand`: what it held, and holds now. `ors` on a schedule.
  @discardableResult
  public borrowing func bitwiseOr(
    _ operand: Value, ordering: AtomicUpdateOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (oldValue: Value, newValue: Value) {
    update("ors", at: Place(fileID: fileID, line: line)) { held in
      held | operand
    }
  }

  /// Flips the bits of `operand`: what it held, and holds now. `xors` on a schedule.
  @discardableResult
  public borrowing func bitwiseXor(
    _ operand: Value, ordering: AtomicUpdateOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (oldValue: Value, newValue: Value) {
    update("xors", at: Place(fileID: fileID, line: line)) { held in
      held ^ operand
    }
  }

  /// Holds the smaller of what it holds and `operand`: what it held, and holds now. `takes the
  /// min` on a schedule.
  @discardableResult
  public borrowing func min(
    _ operand: Value, ordering: AtomicUpdateOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (oldValue: Value, newValue: Value) {
    update("takes the min", at: Place(fileID: fileID, line: line)) { held in
      Swift.min(held, operand)
    }
  }

  /// Holds the larger of what it holds and `operand`: what it held, and holds now. `takes the
  /// max` on a schedule.
  @discardableResult
  public borrowing func max(
    _ operand: Value, ordering: AtomicUpdateOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (oldValue: Value, newValue: Value) {
    update("takes the max", at: Place(fileID: fileID, line: line)) { held in
      Swift.max(held, operand)
    }
  }
}

extension Atomic where Value == Bool {
  /// Holds whether it and `operand` are both true: what it held, and holds now. `ands` on a
  /// schedule.
  @discardableResult
  public borrowing func logicalAnd(
    _ operand: Bool, ordering: AtomicUpdateOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (oldValue: Bool, newValue: Bool) {
    update("ands", at: Place(fileID: fileID, line: line)) { held in
      held && operand
    }
  }

  /// Holds whether it or `operand` is true: what it held, and holds now. `ors` on a schedule.
  @discardableResult
  public borrowing func logicalOr(
    _ operand: Bool, ordering: AtomicUpdateOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (oldValue: Bool, newValue: Bool) {
    update("ors", at: Place(fileID: fileID, line: line)) { held in
      held || operand
    }
  }

  /// Holds whether it and `operand` differ: what it held, and holds now. `xors` on a schedule.
  @discardableResult
  public borrowing func logicalXor(
    _ operand: Bool, ordering: AtomicUpdateOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (oldValue: Bool, newValue: Bool) {
    update("xors", at: Place(fileID: fileID, line: line)) { held in
      held != operand
    }
  }
}
