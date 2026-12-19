@_spi(Points) import ProptasticSync

/// A lock named `name`, for the state of steps run on threads: `lock("account")`. Taking it is a
/// point where proptastic may run another thread, a thread asking for it while another holds it
/// waits, and a failure names it, `waits for "account"`; a deadlock among such locks is found and
/// named. Off a schedule it's a plain lock. It's a `ProptasticSync.Mutex`, which reads as the
/// standard library's `Synchronization.Mutex`, guarding nothing, and isn't reentrant.
///
/// ```swift
/// final class Account: @unchecked Sendable {
///   let lock = Proptastic.lock("account")
///   var balance = 100
///
///   func withdraw(_ amount: Int) -> Bool {
///     lock.withLock { _ in
///       guard balance >= amount else { return false }
///       balance -= amount
///       return true
///     }
///   }
/// }
///
/// let withdrawals = steps { Account() }
///   .step("withdraw", integers(Int.self).atLeast(1).atMost(100)) { account, amount in
///     record(account.withdraw(amount))
///   }
///   .invariant("never overdrawn") { account in account.balance >= 0 }
/// await forAll(withdrawals).threads(2).check()
/// ```
public func lock(_ name: String) -> ProptasticSync.Mutex<Void> {
  ProptasticSync.Mutex((), name: LockName(.given(name)))
}

extension LockName {
  /// As a failure names it: `"account"`, quoted as a value is; `Mutex made at Bank/Account.swift:9`.
  var shown: String {
    switch called {
    case .given(let name): Escaping.quoted(name)
    case .made(let kind, let fileID, let line): "\(kind) made at \(fileID):\(line)"
    }
  }
}

/// What one schedule knows of the locks its threads take: each lock's name, in the order the
/// schedule met it, and which thread holds it. Two met by one schedule under one name are numbered,
/// `"account" #2`, so a failure tells them apart.
struct Locks: Sendable {
  private var names: [UInt64: String] = [:]
  /// How many locks met so far have each name.
  private var counts: [String: Int] = [:]
  private var met: [(serial: UInt64, name: String)] = []
  private var holders: [UInt64: Int] = [:]

  /// `lock`'s name, given it the first time the schedule meets it: numbered when another lock it
  /// met has that name.
  mutating func named(_ lock: LockName) -> String {
    if let name = names[lock.serial] { return name }
    let shown = lock.shown
    let same = counts[shown, default: 0] + 1
    counts[shown] = same
    let name = same == 1 ? shown : "\(shown) #\(same)"
    met.append((lock.serial, name))
    names[lock.serial] = name
    return name
  }

  /// Whether no thread holds the lock `serial`. A lock isn't reentrant: the thread holding it
  /// can't take it again.
  func free(_ serial: UInt64) -> Bool {
    holders[serial] == nil
  }

  /// `thread` takes the lock `serial`, which is free.
  mutating func take(_ serial: UInt64, by thread: Int) {
    holders[serial] = thread
  }

  /// Whether `thread` holds the lock `serial`.
  func holds(_ serial: UInt64, _ thread: Int) -> Bool {
    holders[serial] == thread
  }

  /// `thread` lets go of the lock `serial`: whether it held it.
  mutating func letGo(_ serial: UInt64, by thread: Int) -> Bool {
    guard holds(serial, thread) else { return false }
    holders[serial] = nil
    return true
  }

  /// The locks `thread` holds, in the order the schedule met them: `"London" and "Paris"`, or
  /// `nothing`.
  func held(by thread: Int) -> String {
    let held = met.filter { lock in holders[lock.serial] == thread }.map(\.name)
    return held.isEmpty ? "nothing" : held.joined(separator: " and ")
  }
}

extension Control {
  /// `thread` takes `lock` if it's free; else it waits for it, and another thread goes on. How
  /// it went: `held`, `over` once the schedule is, or nil while it waits.
  mutating func take(_ lock: LockName, by thread: Int) -> Taken? {
    guard !over else { return .over }
    let name = locks.named(lock)
    guard locks.free(lock.serial) else {
      events.append(.detail(thread: thread, text: "waits for " + name))
      waits[thread] = (lock.serial, name)
      decide(from: nil)
      return nil
    }
    locks.take(lock.serial, by: thread)
    events.append(.held(thread: thread, verb: "locks", lock: name))
    return .held
  }

  /// `thread` takes `lock` if it's free, and doesn't wait when it isn't: `held`, `busy`, or `over`
  /// once the schedule is.
  mutating func tryTake(_ lock: LockName, by thread: Int) -> Taken {
    guard !over else { return .over }
    let name = locks.named(lock)
    guard locks.free(lock.serial) else { return .busy }
    locks.take(lock.serial, by: thread)
    events.append(.held(thread: thread, verb: "locks", lock: name))
    return .held
  }

  /// `thread` lets go of `lock`, and each thread waiting for it can go on to try again: whether
  /// it held it. Once the schedule is over, nothing changes, and it held it if it did then.
  mutating func letGo(_ lock: LockName, by thread: Int) -> Bool {
    guard !over else { return locks.holds(lock.serial, thread) }
    guard locks.letGo(lock.serial, by: thread) else { return false }
    for waiting in waits.indices where waits[waiting]?.serial == lock.serial {
      waits[waiting] = nil
    }
    events.append(.held(thread: thread, verb: "unlocks", lock: locks.named(lock)))
    return true
  }

  /// What a thread taking `lock` does next, which a preemption at its point names: `takes
  /// "account"`.
  mutating func taking(_ lock: LockName) -> String {
    "takes " + locks.named(lock)
  }

  /// What a thread trying `lock` does next: `tries to take "account"`.
  mutating func trying(_ lock: LockName) -> String {
    "tries to take " + locks.named(lock)
  }
}
