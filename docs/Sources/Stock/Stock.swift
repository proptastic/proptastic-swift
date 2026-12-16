// "Async code": a shelf that orders take from, an actor that tells its supplier of each take. Its
// take awaits the supplier between its check and its take, so another take can run in between.

/// Who supplies the shelf, told of each take so it can restock.
public actor Supplier {
  /// What it was told was taken, in order.
  public private(set) var taken: [Int] = []

  /// A supplier told of nothing.
  public init() {}

  /// Notes that `quantity` was taken.
  public func took(_ quantity: Int) {
    taken.append(quantity)
  }
}

/// A shelf of stock: `Shelf`, or `FixedShelf`, the fix.
public protocol Stocking: Actor {
  /// What the shelf holds.
  var held: Int { get }
  /// Adds `quantity`.
  func put(_ quantity: Int)
  /// Takes `quantity` if the shelf holds enough, and says whether it did.
  func take(_ quantity: Int) async -> Bool
}

/// A shelf whose take checks, tells its supplier, then takes.
public actor Shelf: Stocking {
  /// What the shelf holds.
  public private(set) var held: Int
  let supplier = Supplier()

  /// A shelf holding `held`.
  public init(holding held: Int) {
    self.held = held
  }

  /// Adds `quantity`.
  public func put(_ quantity: Int) {
    held += quantity
  }

  // snippet: async-take
  /// Takes `quantity` if the shelf holds enough, and says whether it did.
  public func take(_ quantity: Int) async -> Bool {
    guard held >= quantity else { return false }
    await supplier.took(quantity)
    held -= quantity
    return true
  }
  // end snippet
}

/// The fix: a take takes before it awaits the supplier.
public actor FixedShelf: Stocking {
  /// What the shelf holds.
  public private(set) var held: Int
  let supplier = Supplier()

  /// A shelf holding `held`.
  public init(holding held: Int) {
    self.held = held
  }

  /// Adds `quantity`.
  public func put(_ quantity: Int) {
    held += quantity
  }

  // snippet: async-take-fixed
  /// Takes `quantity` if the shelf holds enough, and says whether it did.
  public func take(_ quantity: Int) async -> Bool {
    guard held >= quantity else { return false }
    held -= quantity
    await supplier.took(quantity)
    return true
  }
  // end snippet
}
