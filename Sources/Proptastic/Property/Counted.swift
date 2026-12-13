/// `1 try`, `12 tries`, `1,000 tries` (decision 21).
func counted(_ count: Int, _ one: String, _ many: String) -> String {
  "\(grouped(count)) \(count == 1 ? one : many)"
}

/// A count with its thousands grouped: `1,234,567`.
func grouped(_ count: Int) -> String {
  let digits = Array(String(count))
  var out = ""
  for (index, digit) in digits.enumerated() {
    if index > 0, (digits.count - index) % 3 == 0 { out.append(",") }
    out.append(digit)
  }
  return out
}

/// The failure's text: the check's own message, untouched but for the blank lines at its ends, a
/// blank line, then the header (decision 13).
func failure(_ message: String, header: String) -> String {
  let lines = message.split(separator: "\n", omittingEmptySubsequences: false)
  let isBlank = { (line: Substring) in line.allSatisfy(\.isWhitespace) }
  guard let first = lines.firstIndex(where: { !isBlank($0) }),
    let last = lines.lastIndex(where: { !isBlank($0) })
  else { return header }
  return lines[first...last].joined(separator: "\n") + "\n\n" + header
}
