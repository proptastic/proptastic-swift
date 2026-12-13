- **`@Arbitrary`, from `ProptasticMacros`.** Mark a struct or an enum `@Arbitrary` and
  `any(T.self)` draws it: a struct field by field in the order declared, through its memberwise
  initializer, each stored property by its key path, so `.with(\Trade.quantity, …)` reaches it; an
  enum as one of its cases in the order declared, the first the simplest, each associated value by
  its type. An `indirect` enum that holds itself picks only the cases that end it past 4 levels
  deep. The macros are a product of their own, so a package that uses only `Proptastic` never
  builds swift-syntax; `import ProptasticMacros` brings `Proptastic` with it.
