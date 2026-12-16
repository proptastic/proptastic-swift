// "Follow a model" and the design guides: a trading desk that reserves capacity before it
// executes, spec Reserve's design, with leases timed by a clock the test moves on.

/// How long a reservation holds its capacity unless it's executed.
public let lease = Duration.seconds(30)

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
/// runs out, by the desk's clock, the capacity returns.
public struct ReservationDesk: CustomStringConvertible {
  let quantity: Int
  let limit: Int
  let clock: ManualClock
  /// What the desk holds, executed.
  public private(set) var position: Int
  var statuses: [String: Status] = [:]
  var leases: [String: Duration] = [:]
  /// What an order is checked beside, which a desk with a planted bug changes.
  var held: (ReservationDesk) -> Int = { desk in desk.holding() }
  /// Whether a total is within a limit, which a desk with a planted bug changes.
  var within: (Int, Int) -> Bool = Reservation.within

  /// A desk at `start`, ordering `quantity` at a time up to `limit`, its leases timed by `clock`.
  public init(start: Int, quantity: Int, limit: Int, clock: ManualClock = ManualClock()) {
    (position, self.quantity, self.limit, self.clock) = (start, quantity, limit, clock)
  }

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
  /// lease: one step, so no order slips by.
  public mutating func reserve(_ order: String) {
    guard status(order) == .new else { return }
    let fits = canExecute(held: held(self), amount: quantity)
    if fits {
      leases[order] = clock.now + lease
    }
    statuses[order] = fits ? .approved : .rejected
  }

  /// Executes an approved order: its reservation becomes position.
  public mutating func execute(_ order: String) {
    guard status(order) == .approved else { return }
    position += quantity
    leases[order] = nil
    statuses[order] = .done
  }

  /// What's reserved: the quantity of every lease still running.
  public var reserved: Int {
    quantity * leases.keys.filter { order in !ranOut(order) }.count
  }

  /// An approved order whose lease ran out is expired: it can't execute.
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

// snippet: race-desk
/// Check then execute: the check forgets what's reserved, so two orders
/// can pass it at once.
public func raceDesk(_ desk: ReservationDesk) -> ReservationDesk {
  var desk = desk
  desk.held = { desk in desk.position }
  return desk
}
// end snippet
