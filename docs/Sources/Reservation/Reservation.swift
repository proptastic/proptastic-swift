// "Follow a model" and the design guides: a trading desk that reserves capacity before it
// executes, spec Reserve's design, with leases timed by a clock the test moves on.

/// How long a reservation holds its capacity unless it's executed: past the slowest fill.
public let lease = Duration.seconds(60)

/// The longest the market has taken to fill an order once it's sent. A lease must outlast it: one
/// that ran out first would free the room of an order still filling, and the desk would give it
/// away again.
public let slowestFill = Duration.seconds(45)

/// A desk's refusal to reserve on a lease the slowest fill outlasts.
public struct ShortLease: Error, Equatable, CustomStringConvertible {
  /// The lease it was asked to reserve on.
  public let lease: Duration

  /// The refusal of a lease of `lease`.
  public init(lease: Duration) {
    self.lease = lease
  }

  /// `a lease of 30.0 seconds doesn't outlast the slowest fill, 45.0 seconds`.
  public var description: String {
    "a lease of \(lease) doesn't outlast the slowest fill, \(slowestFill)"
  }
}

/// An order's state, as the spec spells it: `Status.approved.rawValue` is `"approved"`.
public enum Status: String {
  case new, approved, rejected, done, expired
}

/// A clock that stands still until a test moves it on: time passing is a step the test takes.
/// Whoever holds it shares one time.
public final class ManualClock {
  /// The time since the clock started.
  public private(set) var now = Duration.zero

  /// A clock at its start.
  public init() {}

  /// Moves the clock on by `time`.
  public func advance(by time: Duration) {
    now += time
  }
}

/// A trading desk that reserves capacity before it executes. Deciding and reserving is one step,
/// so two orders can't both pass the check on the same position. A reservation is a lease: when it
/// runs out, by the desk's clock, the capacity returns. A lease outlasts the slowest fill, and a
/// desk reopened after a release takes no order for its first lease, so neither a slow fill nor a
/// restart gives away room an order still holds.
public struct ReservationDesk: CustomStringConvertible {
  let quantity: Int
  let limit: Int
  let clock: ManualClock
  /// What the desk holds, executed.
  public private(set) var position: Int
  var statuses: [String: Status] = [:]
  var leases: [String: Duration] = [:]
  /// When it takes its first order: as it opens, or a lease after, reopened.
  var opens: Duration
  /// How long its reservations hold, which a desk with a planted bug shortens.
  var leasing = lease
  /// What an order is checked beside, which a desk with a planted bug changes.
  var held: (ReservationDesk) -> Int = { desk in desk.holding() }
  /// Whether a total is within a limit, which a desk with a planted bug changes.
  var within: (Int, Int) -> Bool = Reservation.within

  /// A desk at `start`, ordering `quantity` at a time up to `limit`, its leases timed by `clock`.
  public init(start: Int, quantity: Int, limit: Int, clock: ManualClock = ManualClock()) {
    (position, self.quantity, self.limit, self.clock) = (start, quantity, limit, clock)
    opens = clock.now
  }

  // snippet: desk-reopened
  /// A desk opened again after a release, from the position the market
  /// has filled. What the desk before it reserved went with it, and those
  /// orders may still fill, so it takes no order until a lease has passed:
  /// by then each has filled, and been counted, or run out.
  public static func reopened(
    position: Int, quantity: Int, limit: Int, clock: ManualClock
  ) -> ReservationDesk {
    var desk = ReservationDesk(
      start: position, quantity: quantity, limit: limit, clock: clock)
    desk.opens = clock.now + lease
    return desk
  }
  // end snippet

  // snippet: desk
  /// Whether an order of `amount` fits beside `held`, within the limit.
  public func canExecute(held: Int, amount: Int) -> Bool {
    within(held + amount, limit)
  }

  /// What an order is checked beside: the position and every reservation.
  func holding() -> Int {
    position + reserved
  }

  /// Decides a new order and, if it fits, reserves its quantity for one
  /// lease: one step, so no order slips by. A desk just reopened takes
  /// none, and a lease that doesn't outlast the slowest fill is refused.
  public mutating func reserve(_ order: String) throws(ShortLease) {
    guard leasing > slowestFill else { throw ShortLease(lease: leasing) }
    guard status(order) == .new else { return }
    let now = clock.now
    let fits = now >= opens && canExecute(held: held(self), amount: quantity)
    if fits {
      leases[order] = now + leasing
    }
    statuses[order] = fits ? .approved : .rejected
  }

  /// An order filled: its quantity becomes position, unless the desk
  /// rejected it or has counted it. That's so whichever desk approved it,
  /// this one or the one before a release, and however late the fill.
  public mutating func execute(_ order: String) {
    let status = status(order)
    guard status != .rejected && status != .done else { return }
    position += quantity
    leases[order] = nil
    statuses[order] = .done
  }

  /// What's reserved: the quantity of every lease still running.
  public var reserved: Int {
    quantity * leases.keys.filter { order in !ranOut(order) }.count
  }

  /// An approved order whose lease ran out is expired: its room is free.
  public func status(_ order: String) -> Status {
    let status = statuses[order] ?? .new
    return status == .approved && ranOut(order) ? .expired : status
  }

  func ranOut(_ order: String) -> Bool {
    leases[order].map { ends in clock.now >= ends } ?? false
  }
  // end snippet

  /// `position 80, reserved 15, A approved`, as a failure shows the desk.
  public var description: String {
    let shown = statuses.keys.sorted().map { order in "\(order) \(status(order).rawValue)" }
    return (["position \(position)", "reserved \(reserved)"] + shown)
      .joined(separator: ", ")
  }
}

// snippet: within
/// The calculation: a total within the limit, the limit itself included.
func within(_ total: Int, _ limit: Int) -> Bool {
  total <= limit
}
// end snippet

// snippet: walkthrough-off-by-one
/// The limit itself is refused: `<` where the calculation says `<=`.
public func offByOneDesk(_ desk: ReservationDesk) -> ReservationDesk {
  var desk = desk
  desk.within = { total, limit in total < limit }
  return desk
}
// end snippet

/// The desk's old lease, 30 seconds, which a fill of 45 outlasts.
public func shortLeaseDesk(_ desk: ReservationDesk) -> ReservationDesk {
  var desk = desk
  desk.leasing = .seconds(30)
  return desk
}

// snippet: race-desk
/// Check then execute: the check forgets what's reserved, so two orders
/// can pass it at once.
public func raceDesk(_ desk: ReservationDesk) -> ReservationDesk {
  var desk = desk
  desk.held = { desk in desk.position }
  return desk
}
// end snippet
