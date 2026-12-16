// The model of the desk's decision, a process of its own that speaks proptastic's model protocol:
// it names itself and its outcomes, then answers each try's values, one order, with whether it
// fits.
import Foundation

// snippet: follows-model
/// The decision, written to be obviously right.
func fits(_ order: Order) -> Bool {
  order.held + order.quantity <= order.limit
}

/// An order, as the model is sent it.
struct Order: Decodable {
  let held: Int
  let quantity: Int
  let limit: Int
}

/// Writes `json` as a line, at once: a pipe's output is otherwise held back.
func say(_ json: Any) {
  let data = try? JSONSerialization.data(withJSONObject: json)
  print(data.flatMap { data in String(bytes: data, encoding: .utf8) } ?? "")
  fflush(stdout)
}

// First the model's name and outcomes, then one answer for each order
// in: the try's values, `[{"held": 0, "quantity": 1, …}]`.
say([
  "model": "Desk.canExecute",
  "outcomes": [
    ["name": "fits", "about": "the order fits within the limit"],
    ["name": "breach", "about": "the order would breach the limit"],
  ],
])
while let line = readLine() {
  let orders = try? JSONDecoder().decode([Order].self, from: Data(line.utf8))
  if let order = orders?.first {
    let fit = fits(order)
    say(["outcome": fit ? "fits" : "breach", "answer": fit])
  } else {
    say(["error": "not an order: \(line)"])
  }
}
// end snippet
