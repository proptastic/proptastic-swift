// The guide on writes that fail: a watchlist saved in place, which a failed save empties, and a
// payment that went through and reported that it hadn't.
import Proptastic
import Testing

// snippet: failing-disk
/// What the watchlist needs of a disk. Any call can fail.
protocol Disk {
  mutating func create(_ file: String) throws
  mutating func append(_ line: String, to file: String) throws
  mutating func rename(_ from: String, to: String) throws
  func lines(of file: String) -> [String]
}
// end snippet

// snippet: failing-save-in-place
/// Saves the watchlist, a symbol a line.
func save(_ symbols: [String], on disk: inout some Disk) throws {
  try disk.create("watchlist")
  for symbol in symbols {
    try disk.append(symbol, to: "watchlist")
  }
}
// end snippet

// snippet: failing-fake-disk
struct DiskFull: Error {}

/// A disk in memory, one of whose calls fails.
struct FlakyDisk: Disk {
  private var files: [String: [String]] = [:]
  private var left: Int?

  /// Lets `calls` work, then fails one.
  mutating func failAfter(_ calls: Int) { left = calls }

  private mutating func call() throws {
    guard let calls = left else { return }
    left = calls == 0 ? nil : calls - 1
    if calls == 0 { throw DiskFull() }
  }

  mutating func create(_ file: String) throws {
    try call()
    files[file] = []
  }

  mutating func append(_ line: String, to file: String) throws {
    try call()
    files[file, default: []].append(line)
  }

  mutating func rename(_ from: String, to: String) throws {
    try call()
    files[to] = files.removeValue(forKey: from)
  }

  func lines(of file: String) -> [String] { files[file] ?? [] }
}
// end snippet

// snippet: failing-save-beside
/// Saves beside the watchlist, then puts the whole of it in place.
func saveWhole(_ symbols: [String], on disk: inout some Disk) throws {
  try disk.create("watchlist.new")
  for symbol in symbols {
    try disk.append(symbol, to: "watchlist.new")
  }
  try disk.rename("watchlist.new", to: "watchlist")
}
// end snippet

struct TimedOut: Error {}

// snippet: failing-pay-again
/// Pays the order, trying again when the call fails.
func pay(_ order: String, _ cents: Int, to bank: inout Bank) throws {
  for tries in 1..<3 {
    do {
      return try bank.charge("\(order)/\(tries)", cents)
    } catch is TimedOut {}
  }
  try bank.charge("\(order)/3", cents)
}
// end snippet

// snippet: failing-fake-bank
/// A bank whose first calls fail, before the charge or after it.
struct Bank {
  var fails: Int
  let charged: Bool
  private var charges: [String: Int] = [:]

  init(fails: Int, charged: Bool) {
    self.fails = fails
    self.charged = charged
  }

  /// Charges once for each key, however often it's asked.
  mutating func charge(_ key: String, _ cents: Int) throws {
    let failing = fails > 0
    if !failing || charged { charges[key] = cents }
    if failing {
      fails -= 1
      throw TimedOut()
    }
  }

  var total: Int { charges.values.reduce(0, +) }
}
// end snippet

// snippet: failing-pay-once
/// Pays the order under one key, so the bank knows a retry.
func payOnce(_ order: String, _ cents: Int, to bank: inout Bank) throws {
  for _ in 1..<3 {
    do {
      return try bank.charge(order, cents)
    } catch is TimedOut {}
  }
  try bank.charge(order, cents)
}
// end snippet

@Suite struct FailingWritesTests {
  // snippet: failing-whole-property
  @Test func aFailedSaveOfTheWholeKeepsTheOldList() async {
    let watchlists = lists(elements("AAPL", "MSFT", "NVDA"))
    let calls = integers().atLeast(0).atMost(9)
    await forAll(
      watchlists.named("old"), watchlists.named("updated"), calls.named("worked")
    ).check { old, updated, worked in
      var disk = FlakyDisk()
      try saveWhole(old, on: &disk)

      disk.failAfter(worked)
      var failed = false
      do { try saveWhole(updated, on: &disk) } catch { failed = true }

      require(25, failed, "the save failed")
      #expect(disk.lines(of: "watchlist") == (failed ? old : updated))
    }
  }
  // end snippet

  @Test func anOrderPaidUnderOneKeyIsChargedOnce() async {
    let cents = integers().atLeast(1).atMost(100_000)
    let calls = integers().atLeast(0).atMost(2)
    await forAll(
      cents.named("cents"), calls.named("fails"), booleans().named("charged")
    ).check { cents, fails, charged in
      var bank = Bank(fails: fails, charged: charged)
      try payOnce("order-1", cents, to: &bank)
      #expect(bank.total == cents)
    }
  }
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct FailingWritesFailingTests {
  // snippet: failing-property
  @Test func aFailedSaveKeepsTheOldList() async {
    let watchlists = lists(elements("AAPL", "MSFT", "NVDA"))
    let calls = integers().atLeast(0).atMost(9)
    await forAll(
      watchlists.named("old"), watchlists.named("updated"), calls.named("worked")
    ).check { old, updated, worked in
      var disk = FlakyDisk()
      try save(old, on: &disk)

      disk.failAfter(worked)
      var failed = false
      do { try save(updated, on: &disk) } catch { failed = true }

      #expect(disk.lines(of: "watchlist") == (failed ? old : updated))
    }
  }
  // end snippet

  // snippet: failing-charged-once
  @Test func anOrderIsChargedOnce() async {
    let cents = integers().atLeast(1).atMost(100_000)
    let calls = integers().atLeast(0).atMost(2)
    await forAll(
      cents.named("cents"), calls.named("fails"), booleans().named("charged")
    ).check { cents, fails, charged in
      var bank = Bank(fails: fails, charged: charged)
      try pay("order-1", cents, to: &bank)
      #expect(bank.total == cents)
    }
  }
  // end snippet
}
