import Foundation

/// The most orders shown. Two threads of a step each, the shape shrinking leaves most races in,
/// have two orders, and three such threads up to six; past four, the ones that got furthest are
/// where the threads' answers part from every order, and more would push the interleaving, the
/// evidence, off the first screen.
private let ordersShown = 4

private let theySaw = "they saw:"
private let oneAtATime = "one at a time:"

private let onTheModel = "on the model:"

/// Why a failure on the model is no race: the threads' answers fit an order of the steps on the
/// code, and no order on the model gives them, so that order differs from the model with no
/// thread but one.
private let notARace =
  "not a race: one at a time, the code gives these answers too, and the model doesn't"

private let threadsLeft = "the threads left:"

/// Why the threads' answers fit no order of their steps, one at a time (decision 111), its lines
/// no wider than `width` where they can break: what each thread saw, the orders tried and where
/// each stopped fitting, the state the threads left when an order ended otherwise, and which steps
/// overlapped, so could have taken effect either way round, `focus` first, the step that stopped
/// fitting first.
///
/// ```text
/// no order of the threads' steps, one at a time, gives what they saw
///   they saw:       thread 1: withdraw(1) → true
///                   thread 2: withdraw(100) → true
///   one at a time:  withdraw(100) → true, then withdraw(1) → false
///                   withdraw(1) → true,   then withdraw(100) → false
///   thread 1's withdraw(1) → true began before thread 2's withdraw(100) and ended after it
/// ```
func noOrder<S>(_ linearizer: Linearizer<S>, focus: Int?, width: Int) -> String {
  let orders = linearizer.tried
  let shown = furthest(orders)
  let ended = shown.contains(where: \.ended)
  let key = (ended ? threadsLeft : oneAtATime).count + 2
  let room = width - 2 - key
  let left = (ended ? linearizer.left : nil).map { left in keyed(threadsLeft, [left], key: key) }
  let tried = listed(shown, tried: orders.count, room: room)
  let saw = keyed(theySaw, sawByThread(linearizer), key: key)
  guard !linearizer.onModel else {
    let heading = "no order of the steps, one at a time on the model, gives what they saw"
    let lines = [heading] + saw + keyed(onTheModel, tried, key: key) + ["  " + notARace]
    return lines.joined(separator: "\n")
  }
  let lines =
    ["no order of the threads' steps, one at a time, gives what they saw"] + saw
    + keyed(oneAtATime, tried, key: key) + (left ?? [])
    + wrapped(overlap(linearizer, focus: focus), width: width)
  return lines.joined(separator: "\n")
}

/// `values` under `label`: the first beside it, the rest below, lined up `key` in: past the
/// longest label, and two spaces, `the threads left:` the longest only when an order ended with
/// every step fitted, so is shown.
func keyed(_ label: String, _ values: [String], key: Int) -> [String] {
  values.enumerated().map { index, value in
    let before = index == 0 ? label : ""
    return "  " + before + String(repeating: " ", count: key - before.count) + value
  }
}

/// `thread 1: withdraw(1) → true`: each thread's steps as they ended, in its order; and before
/// them, where they're searched too, the first steps', `first: withdraw(1) → true`.
func sawByThread<S>(_ linearizer: Linearizer<S>) -> [String] {
  // A thread's steps return in the order it takes them, as it takes one at a time.
  let threads = Set(linearizer.calls.map(\.thread)).sorted()
  return threads.map { thread in
    let steps = linearizer.calls.indices.filter { index in linearizer.calls[index].thread == thread
    }
    let part = thread == Call.first ? "first" : "thread \(thread + 1)"
    return part + ": " + steps.map(linearizer.said).joined(separator: ", ")
  }
}

/// The orders shown: those that got furthest first, as the search tried them among equals.
func furthest(_ orders: [OrderTried]) -> [OrderTried] {
  let lengths = Set(orders.map(\.fitted.count)).sorted(by: >)
  let longestFirst = lengths.flatMap { length in
    orders.filter { order in order.fitted.count == length }
  }
  return Array(longestFirst.prefix(ordersShown))
}

/// A part of an order's line, and what goes before it: ` then `, or nothing.
struct Piece: Equatable {
  let before: String
  let text: String
}

/// Each order shown on a line, its steps joined by `then` and lined up in columns, then how many
/// more were tried, of `tried`, when some aren't shown. When a line passes `room`, none is lined
/// up, and each breaks before a `then`, its next lines two spaces further in.
func listed(_ shown: [OrderTried], tried: Int, room: Int) -> [String] {
  let rows = shown.map(pieces)
  var lines = aligned(rows)
  if lines.contains(where: { line in line.unicodeScalars.count > room }) {
    lines = rows.flatMap { row in broken(row, room: room) }
  }
  let more = tried - rows.count
  if more > 0 {
    lines.append("\(grouped(more)) more \(more == 1 ? "order" : "orders") tried, none further")
  }
  return lines
}

/// An order's parts: each step that fitted as it ended, then the step that didn't, or how the state
/// ended when every step fitted.
func pieces(_ order: OrderTried) -> [Piece] {
  let then = { (index: Int) in index == 0 ? "" : " then " }
  let fitted = order.fitted.enumerated().map { index, fitted in
    Piece(before: then(index), text: fitted + ",")
  }
  guard order.ended else {
    return fitted + [Piece(before: then(order.fitted.count), text: order.stopped)]
  }
  let ends = "the state ends as " + order.stopped
  return fitted
    + [fitted.isEmpty ? Piece(before: "", text: ends) : Piece(before: " ", text: "and " + ends)]
}

/// Each row on a line, a part padded to the widest in its column of those with more after.
func aligned(_ rows: [[Piece]]) -> [String] {
  var widths: [Int] = []
  for row in rows {
    for (column, piece) in row.dropLast().enumerated() {
      let width = piece.text.unicodeScalars.count
      if column < widths.count {
        widths[column] = max(widths[column], width)
      } else {
        widths.append(width)
      }
    }
  }
  return rows.map { row in
    row.enumerated().map { column, piece in
      let pad = column + 1 < row.count ? widths[column] - piece.text.unicodeScalars.count : 0
      return piece.before + piece.text + String(repeating: " ", count: pad)
    }
    .joined()
  }
}

/// A row broken into lines of at most `room`, where it can be: before a part.
func broken(_ row: [Piece], room: Int) -> [String] {
  var lines: [String] = []
  var line = ""
  for piece in row {
    let length = (line + piece.before + piece.text).unicodeScalars.count
    if !line.isEmpty && length > room {
      lines.append(line)
      let word = piece.before.trimmingCharacters(in: .whitespaces)
      line = "  " + (word.isEmpty ? "" : word + " ")
    } else {
      line += piece.before
    }
    line += piece.text
  }
  return lines + [line]
}
