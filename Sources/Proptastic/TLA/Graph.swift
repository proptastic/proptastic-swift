import Foundation

/// A spec's state graph, as TLC dumps it with `-dump dot,actionlabels` (decision 34): each state and
/// its variables, the initial ones filled, and each edge, its action named by the `last` its target
/// keeps, `<<"Reserve", A>>`, which the module `Followed` writes adds.
struct Graph {
  /// Each state by the id TLC gave it.
  var states: [String: TLAState] = [:]
  /// The states the spec starts from, in the graph's order.
  var initial: [String] = []
  /// For a state and an action, the states the action reaches, in the graph's order.
  var next: [Taking: [String]] = [:]
  /// The spec's actions, in the order the graph first takes them.
  var actions: [String] = []
  /// How many edges it has.
  var edges = 0

  /// A state and an action taken from it.
  struct Taking: Hashable {
    let from: String
    let action: String
  }

  /// Spec `name`'s graph from the file `file`, or why it can't be followed.
  static func read(_ name: String, at file: URL) throws(ModelFailure) -> Graph {
    guard let text = try? String(contentsOf: file, encoding: .utf8) else {
      throw ModelFailure(
        description: "proptastic: couldn't read spec \(name)'s graph \(file.path): run TLC with "
          + "-dump dot,actionlabels")
    }
    return try of(name, text)
  }

  /// Spec `name`'s graph from TLC's `text`, or why it can't be followed: a state's value that can't
  /// be read, or no `last`.
  static func of(_ name: String, _ text: String) throws(ModelFailure) -> Graph {
    var graph = Graph()
    var edges: [Edge] = []
    for line in Self.lines(text) {
      if let edge = Edge(line) {
        edges.append(edge)
      } else if let node = Node(line) {
        try graph.add(node, of: name)
      }
    }
    if graph.states.values.contains(where: { state in state["last"] == nil }) {
      throw ModelFailure(
        description: "proptastic: spec \(name)'s graph has no `last` history variable, which says "
          + "which step each edge is: dump it from the module Models.build() writes, which adds "
          + "it, or a step the code silently drops would pass, as every spec allows a step that "
          + "changes nothing")
    }
    for edge in edges { graph.add(edge) }
    return graph
  }

  /// `text`'s lines, each break a line feed, with or without a return before it.
  private static func lines(_ text: String) -> [Substring] {
    text.split(omittingEmptySubsequences: false) { character in
      character == "\n" || character == "\r\n"
    }
  }

  /// The state `node` names, its variables read, initial when it's filled.
  private mutating func add(_ node: Node, of name: String) throws(ModelFailure) {
    do {
      states[node.id] = try Self.state(of: Self.unescaped(node.label))
    } catch {
      throw ModelFailure(description: "proptastic: spec \(name)'s graph: \(error.reason)")
    }
    if node.filled, !initial.contains(node.id) { initial.append(node.id) }
  }

  /// An edge, its action named by the `last` it reaches, `<<"Reserve", A>>`: a module proptastic
  /// wrote labels every edge with the relation's own name.
  private mutating func add(_ edge: Edge) {
    var action = edge.label
    if case .seq(let last) = states[edge.to]?["last"], case .text(let recorded) = last.first {
      action = recorded
    }
    let taking = Taking(from: edge.from, action: action)
    if !(next[taking]?.contains(edge.to) ?? false) { next[taking, default: []].append(edge.to) }
    if !actions.contains(action) { actions.append(action) }
    edges += 1
  }

  /// The variables the graph's states have, `last` among them, by name.
  var variables: [String] {
    states.values.first.map { state in state.keys.sorted() } ?? []
  }

  /// TLC's escapes in a label undone: `\\`, `\n` and `\"`.
  static func unescaped(_ label: Substring) -> String {
    var out = ""
    var escaping = false
    for character in label {
      if escaping {
        out.append(character == "n" ? "\n" : character)
        escaping = false
      } else if character == "\\" {
        escaping = true
      } else {
        out.append(character)
      }
    }
    return escaping ? out + "\\" : out
  }

  /// `/\ position = 80\n/\ status = (A :> "new")`: each variable, its value read.
  static func state(of label: String) throws(NotTLA) -> TLAState {
    var state: TLAState = [:]
    for part in label.split(separator: "\n/\\ ", omittingEmptySubsequences: false) {
      let line = part.hasPrefix("/\\ ") ? part.dropFirst(3) : part
      guard let equals = line.range(of: " = ") else { continue }
      let name = line[..<equals.lowerBound]
      guard !name.isEmpty, name.unicodeScalars.allSatisfy(TLA.inWord) else { continue }
      state[String(name)] = try TLA.read(String(line[equals.upperBound...]))
    }
    return state
  }
}

/// `-5167631918536747601 -> 1045069758526690793 [label="FollowedNext",…];`: an edge, its states and
/// the label TLC gave its action.
private struct Edge {
  let from: String
  let to: String
  let label: String

  init?(_ line: Substring) {
    guard let arrow = line.range(of: " -> ") else { return nil }
    let rest = line[arrow.upperBound...]
    guard let opens = rest.range(of: " [label=\"") else { return nil }
    let label = rest[opens.upperBound...].prefix { character in character != "\"" }
    from = String(line[..<arrow.lowerBound])
    to = String(rest[..<opens.lowerBound])
    self.label = String(label)
    guard TLA.whole(from), TLA.whole(to), !label.isEmpty,
      label.unicodeScalars.allSatisfy(TLA.inWord)
    else { return nil }
  }
}

/// `5019211211640029179 [label="/\\ i = 0",style = filled]`: a state's id, its label as written,
/// and whether it's filled, as an initial state is.
private struct Node {
  let id: String
  let label: Substring
  let filled: Bool

  init?(_ line: Substring) {
    guard let opens = line.range(of: " [label=\"") else { return nil }
    id = String(line[..<opens.lowerBound])
    let rest = line[opens.upperBound...]
    guard TLA.whole(id), let end = Self.end(of: rest) else { return nil }
    label = rest[..<end]
    filled = rest[end...].contains("filled")
  }

  /// Where the label in `rest` ends: its first quote no backslash escapes.
  private static func end(of rest: Substring) -> Substring.Index? {
    var escaped = false
    for index in rest.indices {
      if rest[index] == "\"", !escaped { return index }
      escaped = rest[index] == "\\" && !escaped
    }
    return nil
  }
}
