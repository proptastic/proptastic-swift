import Foundation

/// Values a step makes that later steps use, such as an account it opens, named `name`, a word a
/// number can follow: `let accounts = handles("account", of: Account.self)`. A step keeps one with
/// `accounts.keep(bank.open())`; in another step's arguments, `.step("deposit", accounts,
/// amounts()) { … }`, the handles draw one the run kept and hasn't dropped, as one choice among the
/// live ones in the order they were kept, the first the simplest. A step with none to draw is
/// skipped, as one whose precondition doesn't hold, so shrinking that deletes the step that kept
/// one makes the steps that used it use another, or skips them.
///
/// A failure names each by its name and its number, `let account1 = open()` then
/// `deposit(account1, 1)`, and pins it `handle("account", 1)` (decision 105).
///
/// ```swift
/// let accounts = handles("account", of: Int.self)
/// let bank = steps { [Int64]() }
///   .step("open") { balances in
///     balances.append(0)
///     accounts.keep(balances.count - 1)
///   }
///   .step("deposit", accounts, integers(Int64.self).atLeast(1).atMost(100)) {
///     balances, account, amount in balances[account] += amount
///   }
///   .invariant("no balance below zero") { balances in balances.allSatisfy { $0 >= 0 } }
/// await forAll(bank).check()
/// ```
public func handles<T>(_ name: String, of type: T.Type) -> Handles<T> {
  Handles(name: name)
}

/// The handle the handles named `name` kept `number`th in the run, from 1, as a pin names an
/// argument a step drew from handles: `step("deposit", handle("account", 1), 5 as Int64)`. A
/// replay takes its own run's value kept under that number, and skips the step while it hasn't
/// kept one.
///
/// ```swift
/// let accounts = handles("account", of: Int.self)
/// let bank = steps { [Int64]() }
///   .step("open") { balances in
///     balances.append(0)
///     accounts.keep(balances.count - 1)
///   }
///   .step("deposit", accounts, integers(Int64.self).atLeast(1).atMost(100)) {
///     balances, account, amount in balances[account] += amount
///   }
///   .invariant("no balance below zero") { balances in balances.allSatisfy { $0 >= 0 } }
/// let deposit = step("deposit", handle("account", 1), 5 as Int64)
/// await forAll(bank).example(step("open"), deposit).check()
/// ```
public func handle(_ name: String, _ number: Int) -> KeptHandle {
  KeptHandle(name: name, number: number)
}

/// Values steps make that later steps use, made by `handles(…)`.
public struct Handles<T>: Argument, Sendable {
  /// What a step that draws them takes: one of the values kept.
  public typealias Value = T

  /// The name each handle is printed with, before its number: `account`.
  let name: String

  /// Keeps `value`, which the step being taken made, for later steps to draw, and returns it:
  /// `accounts.keep(bank.open())`. Outside a step it keeps nothing.
  ///
  /// ```swift
  /// struct Server {
  ///   var open: Set<Int> = []
  ///   var next = 1
  /// }
  ///
  /// let sessions = handles("session", of: Int.self)
  /// let server = steps { Server() }
  ///   .step("login") { server in
  ///     server.open.insert(sessions.keep(server.next))
  ///     server.next += 1
  ///   }
  ///   .step("ping", sessions) { server, session in #expect(server.open.contains(session)) }
  /// await forAll(server).check()
  /// ```
  @discardableResult
  public func keep(_ value: T) -> T {
    Pool.current?.keep(value, as: name)
    return value
  }

  /// One of the live handles, by a choice among them, the first kept the simplest; with none live,
  /// a handle that names none, so the step is skipped. Steps that draw them are drawn as the run
  /// takes them.
  @_documentation(visibility: internal)
  public func drawer<S>(on state: S.Type) -> ArgumentDrawer<S, T> {
    var drawer = ArgumentDrawer<S, T>(resolve: resolved) { source, drawing in
      guard let live = drawing?.pool.live(name) else { return () }
      let pick = Int(source.choice(UInt64(max(live.count - 1, 0))))
      return KeptHandle(name: name, number: live.isEmpty ? 0 : live[pick])
    }
    drawer.takes = String(describing: KeptHandle.self)
    drawer.gives = { given in given is KeptHandle }
    drawer.asItGoes = true
    if !isWord(name) {
      drawer.refusal =
        "handles are named as a word a number can follow, such as \"account\": "
        + Escaping.quoted(name)
    }
    return drawer
  }

  /// The value `drawn`, a handle, names in the pool of the step being taken; it throws `NotLive`
  /// while it isn't.
  private func resolved(_ drawn: Any) throws -> T {
    guard let value = try Pool.current?.value(try typed(drawn, as: KeptHandle.self), as: T.self)
    else { throw NotLive() }
    return value
  }
}

extension Handles where T: Equatable {
  /// The step being taken is done with `value`, such as an account it closed: each live handle
  /// holding a value equal to it goes, and no later step draws it. Outside a step it does nothing.
  ///
  /// ```swift
  /// struct Server {
  ///   var open: Set<Int> = []
  ///   var next = 1
  /// }
  ///
  /// let sessions = handles("session", of: Int.self)
  /// let server = steps { Server() }
  ///   .step("login") { server in
  ///     server.open.insert(sessions.keep(server.next))
  ///     server.next += 1
  ///   }
  ///   .step("logout", sessions) { server, session in
  ///     server.open.remove(session)
  ///     sessions.drop(session)
  ///   }
  ///   .step("ping", sessions) { server, session in #expect(server.open.contains(session)) }
  /// await forAll(server).check()
  /// ```
  public func drop(_ value: T) {
    Pool.current?.drop(name) { kept in kept as? T == value }
  }
}

/// Whether `name` reads as one word with a number after it: a letter, then letters, digits or
/// underscores, not ending in a digit.
func isWord(_ name: String) -> Bool {
  name.wholeMatch(of: /[A-Za-z](?:[A-Za-z0-9_]*[A-Za-z_])?/) != nil
}

/// A handle a step drew, or a pin names: the `number`th its handles named `name` kept in the run,
/// from 1. Shown `account1`, pinned `handle("account", 1)`.
public struct KeptHandle: Hashable, Sendable, CustomStringConvertible {
  let name: String
  let number: Int

  /// How a failure shows it: its name and its number, `account1`.
  public var description: String { name + String(number) }
}

extension KeptHandle: WritesItself {
  /// How a pin writes it: `handle("account", 1)`.
  var written: Spelled { .text("handle(\(Escaping.quoted(name)), \(number))") }
}

/// A value that says how a pin writes it, where reflecting it wouldn't.
protocol WritesItself {
  /// It as Swift source.
  var written: Spelled { get }
}

/// A handle drawn that isn't live in the run taking the step, as the step that kept it was
/// deleted, or one dropped it: the step is skipped.
struct NotLive: Error {}

/// The handles one run of steps kept, by their name, numbered in the order kept, from 1, and which
/// are live: a step drops one with `drop`. Each run has its own, so a replay keeps its own values
/// under the same numbers. It's the task's while it takes a step, and keeps what it keeps behind a
/// lock, as a step may keep or drop from another thread.
final class Pool: @unchecked Sendable {
  /// The pool of the step being taken on this task, if one is.
  @TaskLocal static var current: Pool?

  private let lock = NSLock()
  private var kept: [String: [Any]] = [:]
  private var dropped: Set<KeptHandle> = []
  /// What the step being taken kept, in order.
  private var byTheStep: [KeptHandle] = []

  /// Keeps `value` as the next of `name`'s handles.
  func keep(_ value: Any, as name: String) {
    lock.withLock {
      var values = kept.removeValue(forKey: name) ?? []
      values.append(value)
      kept[name] = values
      byTheStep.append(KeptHandle(name: name, number: values.count))
    }
  }

  /// Drops each of `name`'s handles whose value is `equal`.
  func drop(_ name: String, where equal: (Any) -> Bool) {
    lock.withLock {
      for (place, value) in kept[name, default: []].enumerated() where equal(value) {
        dropped.insert(KeptHandle(name: name, number: place + 1))
      }
    }
  }

  /// The numbers of `name`'s live handles, in the order they were kept.
  func live(_ name: String) -> [Int] {
    lock.withLock {
      let count = kept[name, default: []].count
      return (0..<count).map { place in place + 1 }.filter { number in
        !dropped.contains(KeptHandle(name: name, number: number))
      }
    }
  }

  /// The value `handle` names, while it's live; nil when it isn't. It throws `HandleTypes` when
  /// its handles hold another type than `T`.
  func value<T>(_ handle: KeptHandle, as _: T.Type) throws -> T? {
    let value = lock.withLock { () -> Any? in
      let values = kept[handle.name, default: []]
      let live = values.indices.contains(handle.number - 1) && !dropped.contains(handle)
      return live ? values[handle.number - 1] : nil
    }
    guard let value else { return nil }
    guard let typed = value as? T else { throw HandleTypes(handle.name, value, T.self) }
    return typed
  }

  /// Takes `take` with this pool as the task's, keeping what it keeps here: the handles it kept,
  /// in order, and what it threw, if it threw.
  func taking(_ take: () throws -> Void) -> (kept: [KeptHandle], thrown: (any Error)?) {
    var thrown: (any Error)?
    Pool.$current.withValue(self) {
      do { try take() } catch { thrown = error }
    }
    return lock.withLock {
      defer { byTheStep = [] }
      return (byTheStep, thrown)
    }
  }
}

/// Handles of one name that hold another type than a step draws them as: the step fails.
struct HandleTypes: Error {
  let message: String

  init<T>(_ name: String, _ held: Any, _ drawn: T.Type) {
    message = """
      proptastic: the handles \(Escaping.quoted(name)) hold \(type(of: held)), and a step draws \
      them as \(T.self): give each name one type
      """
  }
}
