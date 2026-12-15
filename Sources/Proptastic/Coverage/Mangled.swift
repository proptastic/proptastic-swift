/// What a function's mangled Swift name says of where it is: the module that holds it, read from
/// the name's first identifier (`$s6Reader5parse…` is in `Reader`), so only the code under test's
/// own modules count, never proptastic's (decision 165, E22).
enum Mangled {
  /// proptastic's own modules, whose code never counts.
  static let proptastics: Set<String> = [
    "Proptastic", "ProptasticModels", "ProptasticProbes", "ProptasticSync",
  ]

  /// The module that holds the function named `symbol`; nil when it isn't a Swift name, or its
  /// context isn't a module of its own, as the standard library's (`$ss…`, `$sSa…`) and C's
  /// (`$sSo…`) aren't.
  static func module(of symbol: String) -> String? {
    guard symbol.hasPrefix("$s") else { return nil }
    let rest = symbol.dropFirst(2)
    let digits = rest.prefix { $0.isASCII && $0.isNumber }
    guard digits.first != "0", let length = Int(digits) else { return nil }
    let name = rest.dropFirst(digits.count).prefix(length)
    return name.count == length ? String(name) : nil
  }

  /// Whether the function named `symbol` is proptastic's: in one of its modules, or compiled for
  /// one of its types, as a generic of the code under test specialised for a proptastic type is,
  /// whose name has the module's identifier among its arguments.
  static func isProptastics(_ symbol: String) -> Bool {
    proptastics.contains { module in
      let identifier = "\(module.utf8.count)\(module)"
      return symbol.ranges(of: identifier).contains { found in
        symbol[..<found.lowerBound].last.map { !$0.isNumber } ?? true
      }
    }
  }

  /// Whether the function named `symbol` counts: it's in one of `modules`, and isn't proptastic's.
  static func counts(_ symbol: String, covering modules: Set<String>) -> Bool {
    module(of: symbol).map(modules.contains) == true && !isProptastics(symbol)
  }
}
