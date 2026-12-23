// swift-tools-version: 6.2
// The Swift code proptastic's docs show, compiled and run, and what it prints.
import Foundation
import PackageDescription

/// The repository's root, the library this package depends on by path: named by its folder, as
/// SwiftPM names a package it reaches by path, whatever the clone is called.
let library = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().lastPathComponent

let package = Package(
  name: "docs",
  platforms: [.macOS(.v15), .iOS(.v18)],
  dependencies: [
    .package(path: ".."),
    // The domains guide's other libraries, whose types it draws: Time's dates and swift-money's
    // amounts. The docs' alone, never the library's.
    .package(url: "https://github.com/davedelong/time.git", exact: "1.0.3"),
    .package(url: "https://github.com/PaulRWillis/swift-money.git", exact: "0.39.1"),
  ],
  targets: [
    .target(name: "Sort", swiftSettings: [.treatAllWarnings(as: .error)]),
    // The quickstart's sort as its last step fixes it.
    .target(name: "SortFixed", swiftSettings: [.treatAllWarnings(as: .error)]),
    .testTarget(
      name: "SortTests",
      dependencies: ["Sort", "SortFixed", .product(name: "Proptastic", package: library)],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // proptastic.io's first example, a bill split that loses a cent.
    .target(name: "Bill", swiftSettings: [.treatAllWarnings(as: .error)]),
    .testTarget(
      name: "BillTests",
      dependencies: ["Bill", .product(name: "Proptastic", package: library)],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The pattern pages' code, each with its page's bug, and the properties that find them.
    .target(name: "Patterns", swiftSettings: [.treatAllWarnings(as: .error)]),
    .testTarget(
      name: "PatternsTests",
      dependencies: ["Patterns", .product(name: "Proptastic", package: library)],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The banks the bank account's pages test, and their properties.
    .target(name: "Bank", swiftSettings: [.treatAllWarnings(as: .error)]),
    .testTarget(
      name: "BankTests",
      dependencies: ["Bank", .product(name: "Proptastic", package: library)],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The concept pages' properties.
    .testTarget(
      name: "ConceptsTests",
      dependencies: [
        "Bank", "Patterns",
        .product(name: "Proptastic", package: library),
        .product(name: "ProptasticMacros", package: library),
      ],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The domains guide's properties, and the trades and orders they draw.
    .testTarget(
      name: "DomainsTests",
      dependencies: [
        .product(name: "Proptastic", package: library),
        .product(name: "ProptasticMacros", package: library),
      ],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The domains guide's type from another library: a desk's settlement on Time's dates, and
    // the properties that draw Time's dates and swift-money's amounts.
    .target(
      name: "Settlement", dependencies: [.product(name: "Time", package: "time")],
      swiftSettings: [.treatAllWarnings(as: .error)]),
    .testTarget(
      name: "AnotherLibraryTests",
      dependencies: [
        "Settlement",
        .product(name: "Proptastic", package: library),
        .product(name: "Time", package: "time"),
        .product(name: "SwiftMoneyCore", package: "swift-money"),
      ],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The dates guide's certificates, business calendar and spreadsheet cells, and their
    // properties.
    .target(name: "Desk", swiftSettings: [.treatAllWarnings(as: .error)]),
    .testTarget(
      name: "DatesTests",
      dependencies: [
        "Desk",
        .product(name: "Proptastic", package: library),
        .product(name: "ProptasticSerials", package: library),
      ],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The formats guide's properties: paths, number-like text, a colour and locales.
    .testTarget(
      name: "FormatsTests",
      dependencies: [
        .product(name: "Proptastic", package: library),
        .product(name: "ProptasticPaths", package: library),
      ],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The cheatsheet's properties.
    .testTarget(
      name: "CheatsheetTests",
      dependencies: [
        .product(name: "Proptastic", package: library),
        .product(name: "ProptasticIdentifiers", package: library),
        .product(name: "ProptasticMacros", package: library),
        .product(name: "ProptasticSerials", package: library),
        .product(name: "ProptasticSync", package: library),
      ],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // Test first's paging, as the worked example has it at each step, and its properties.
    .target(name: "Paging", swiftSettings: [.treatAllWarnings(as: .error)]),
    .testTarget(
      name: "PagingTests",
      dependencies: ["Paging", .product(name: "Proptastic", package: library)],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // Coverage-guided fuzzing's header reader, with its bug, and its properties.
    .target(name: "Fuzzing", swiftSettings: [.treatAllWarnings(as: .error)]),
    .testTarget(
      name: "FuzzingTests",
      dependencies: ["Fuzzing", .product(name: "Proptastic", package: library)],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // Stateful testing's banks and purse, each with its bug.
    .target(name: "Stateful", swiftSettings: [.treatAllWarnings(as: .error)]),
    // Follow a model's batched counter, with its bug and fixed, each a module of its own.
    .target(name: "Counter", swiftSettings: [.treatAllWarnings(as: .error)]),
    .target(name: "CounterFixed", swiftSettings: [.treatAllWarnings(as: .error)]),
    // Spec Reserve's desk, which reserves before it executes, with planted bugs.
    .target(name: "Reservation", swiftSettings: [.treatAllWarnings(as: .error)]),
    // From code to design's inherited desk, which checks and executes in two steps.
    .target(name: "Inherited", swiftSettings: [.treatAllWarnings(as: .error)]),
    // Finding a deadlock's books and desks, the inherited and the fix.
    .target(
      name: "Deadlock",
      dependencies: [.product(name: "ProptasticSync", package: library)],
      swiftSettings: [.treatAllWarnings(as: .error)]),
    // Races in plain code's counter and books, over ProptasticSync by the PROPTASTIC condition,
    // which this target, only ever tested, always sets.
    .target(
      name: "Races",
      dependencies: [.product(name: "ProptasticSync", package: library)],
      swiftSettings: [.define("PROPTASTIC"), .treatAllWarnings(as: .error)]),
    // Async code's shelf, an actor whose take awaits its supplier, and its fix.
    .target(name: "Stock", swiftSettings: [.treatAllWarnings(as: .error)]),
    // Concurrency's account, which threads share, and its fix.
    .target(
      name: "SharedAccount",
      dependencies: [.product(name: "ProptasticSync", package: library)],
      swiftSettings: [.treatAllWarnings(as: .error)]),
    // The stateful pages' steps: following a model, the bank account and stateful testing.
    .testTarget(
      name: "StepsTests",
      dependencies: [
        "Counter", "CounterFixed", "Bank", "Stateful", "Reservation", "Inherited", "SharedAccount",
        "Deadlock", "Races", "Stock",
        .product(name: "Proptastic", package: library),
        .product(name: "ProptasticMacros", package: library),
      ],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // How sure is a pass's calendar, with its bug and fixed, and the leap-year rule as a model,
    // a program of its own.
    .target(name: "Calendar", swiftSettings: [.treatAllWarnings(as: .error)]),
    .target(name: "CalendarFixed", swiftSettings: [.treatAllWarnings(as: .error)]),
    .executableTarget(name: "leap-model", swiftSettings: [.treatAllWarnings(as: .error)]),
    // Follow a model's trading desk, and its decision as a model, a program of its own.
    .target(name: "Trading", swiftSettings: [.treatAllWarnings(as: .error)]),
    .executableTarget(name: "desk-model", swiftSettings: [.treatAllWarnings(as: .error)]),
    .testTarget(
      name: "ModelsTests",
      dependencies: [
        "Calendar", "CalendarFixed", "Trading", .product(name: "Proptastic", package: library),
      ],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The models' build step, `swift run Models`: each spec's graph dumped beside it, and the
    // Lean models built.
    .executableTarget(
      name: "Models",
      dependencies: [.product(name: "ProptasticModels", package: library)],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The API reference's examples: each Swift listing of the library's doc comments written as
    // a test on every build, by the plugin, and run, never committed, so the reference shows only
    // code that builds and passes (the contract's D9). Its own tests hold every word of the
    // vocabulary to an example in a declaration that spells it.
    .target(name: "DocExamples", swiftSettings: [.treatAllWarnings(as: .error)]),
    .executableTarget(
      name: "doc-examples", dependencies: ["DocExamples"],
      swiftSettings: [.treatAllWarnings(as: .error)]),
    .plugin(name: "DocExamplesPlugin", capability: .buildTool(), dependencies: ["doc-examples"]),
    // The examples' tests, which import every library product, and set PROPTASTIC as a package
    // that tests its code over ProptasticSync does.
    .testTarget(
      name: "DocExamplesTests",
      dependencies: [
        "DocExamples",
        .product(name: "Proptastic", package: library),
        .product(name: "ProptasticIdentifiers", package: library),
        .product(name: "ProptasticInternet", package: library),
        .product(name: "ProptasticMacros", package: library),
        .product(name: "ProptasticModels", package: library),
        .product(name: "ProptasticPaths", package: library),
        .product(name: "ProptasticSerials", package: library),
        .product(name: "ProptasticSync", package: library),
      ],
      swiftSettings: [.define("PROPTASTIC"), .treatAllWarnings(as: .error)],
      plugins: ["DocExamplesPlugin"]
    ),
    // What holds the pages to this package: every snippet and capture exported to swift.json,
    // and each property that fails on purpose run alone, what it printed held.
    .testTarget(name: "DocsTests", swiftSettings: [.treatAllWarnings(as: .error)]),
  ]
)
