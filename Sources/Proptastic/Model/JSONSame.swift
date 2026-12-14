extension ModelJSON {
  /// Whether the model's answer, `said` as read, is the code's, `self` as written (decision 33):
  /// equal, but where the code's is a set, the model's array holds the same members in any order,
  /// each counting once; an object's members compared by name, whatever their order; and two
  /// numbers that aren't one, `NaN`, the same answer, as Java's `Double.equals` holds.
  func allows(_ said: ModelJSON) -> Bool {
    switch (said, self) {
    case (.array(let items), .set(let members)), (.set(let items), .set(let members)):
      return items.allSatisfy { item in members.contains { member in member.allows(item) } }
        && members.allSatisfy { member in items.contains { item in member.allows(item) } }
    case (.array(let items), .array(let codes)):
      return items.count == codes.count
        && zip(items, codes).allSatisfy { item, code in code.allows(item) }
    case (.object(let members), .object(let fields)):
      return Self.names(members) == Self.names(fields)
        && fields.allSatisfy { field in
          said[field.name].map { member in self[field.name]?.allows(member) == true } == true
        }
    case (.float(let one), .float(let other)):
      return one.bitPattern == other.bitPattern || (one.isNaN && other.isNaN)
    default:
      return said == self
    }
  }

  /// An object's member names, each once.
  private static func names(_ members: [Member]) -> Set<String> {
    Set(members.map(\.name))
  }
}
