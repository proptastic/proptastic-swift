/// A lock a thread's column has named.
private struct ColumnLock: Hashable {
  let thread: Int
  let lock: String
}

/// The locks in an interleaving, as few lines as say them (decision 111): a lock taken and let go
/// by a thread with nothing between is one line, `locks and unlocks "account"`; and where the
/// schedule named one lock in all, a column names it the first time, then says `locks`,
/// `unlocks`, as it can only be that one. With two or more, every line names its lock.
func compacted(_ events: [Move]) -> [Move] {
  let oneLock = Set(events.compactMap(\.lock)).count == 1
  var named: Set<ColumnLock> = []
  var kept: [Move] = []
  var letGo = false
  for (index, event) in events.enumerated() {
    guard !letGo else {
      letGo = false
      continue
    }
    guard case .held(let thread, var verb, let lock) = event else {
      kept.append(event)
      continue
    }
    let next = events.dropFirst(index + 1).first
    if verb == "locks", next == .held(thread: thread, verb: "unlocks", lock: lock) {
      verb = "locks and unlocks"
      letGo = true
    }
    let first = named.insert(ColumnLock(thread: thread, lock: lock)).inserted
    let unnamed = oneLock && !first
    kept.append(
      unnamed ? .detail(thread: thread, text: verb) : .held(thread: thread, verb: verb, lock: lock))
  }
  return kept
}

extension Move {
  /// The lock it took or let go, if it did.
  var lock: String? {
    guard case .held(_, _, let lock) = self else { return nil }
    return lock
  }
}
