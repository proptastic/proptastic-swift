// swift-tools-version: 6.2
// proptastic's Swift edition: property-based testing that reads the same in every language.
// Swift 6.2 is the oldest toolchain it builds with (Brian, 12 Dec 2026), and macOS 15 and iOS 18
// the oldest systems, for `Int128` and the task executors steps on threads run on.
import CompilerPluginSupport
import Foundation
import PackageDescription

/// Whether this is the build with sanitizer coverage `just probes` makes, which has no macros:
/// they run in the compiler, not under a test, and their plugin, an executable of its own, would
/// call the probes' callbacks without linking them.
let instrumented = ProcessInfo.processInfo.environment["PROPTASTIC_INSTRUMENTED"] != nil

/// The targets of the macros, in every build but the instrumented one.
let macros: Set<String> = ["ProptasticMacrosPlugin", "ProptasticMacros", "ProptasticMacrosTests"]

let package = Package(
  name: "proptastic",
  platforms: [.macOS(.v15), .iOS(.v18)],
  products: [
    .library(name: "Proptastic", targets: ["Proptastic"]),
    // The synchronisation the code under test imports in place of `Synchronization` under
    // `#if PROPTASTIC`, so steps on threads switch inside it (E22): a product of its own, with no
    // test framework in it, as code that isn't a test's depends on it.
    .library(name: "ProptasticSync", targets: ["ProptasticSync"]),
    // Building the models the tests follow (E31): `Models.build()`, run from an executable of the
    // package's own before the tests. A product of its own that links neither Testing nor
    // XCTest, which an ordinary executable can't load on macOS, where they're Xcode's.
    .library(name: "ProptasticModels", targets: ["ProptasticModels"]),
    // The macros, `@Arbitrary` and `@StepBuilder`, in a product of their own: only a package that uses one builds
    // swift-syntax, so `Proptastic` itself builds without it (the Swift edition plan's Q9).
    .library(name: "ProptasticMacros", targets: ["ProptasticMacros"]),
    // The modules, each a product of its own that a test file imports, as Rust puts each behind
    // a feature and Java in a package: identifiers with a check (decision 98).
    .library(name: "ProptasticIdentifiers", targets: ["ProptasticIdentifiers"]),
    // Spreadsheet serial dates (decision 85).
    .library(name: "ProptasticSerials", targets: ["ProptasticSerials"]),
    // Path text with the names that broke real tools (decision 120, E32).
    .library(name: "ProptasticPaths", targets: ["ProptasticPaths"]),
    // IP addresses, host names, emails and URLs (decision 94, the plan's PD11).
    .library(name: "ProptasticInternet", targets: ["ProptasticInternet"]),
  ].filter { product in !instrumented || !product.name.hasPrefix("ProptasticMacros") },
  dependencies: [
    // Pinned exactly, to the version Swift 6.2, the oldest toolchain, ships prebuilt.
    .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "602.0.0")
  ],
  targets: [
    .target(
      name: "Proptastic",
      dependencies: ["ProptasticProbes", "ProptasticLoad", "ProptasticSync", "ProptasticModels"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // `Mutex`, `Atomic` and an `OSAllocatedUnfairLock`-shaped lock, which a schedule sees taken:
    // what the code under test imports. In the instrumented build too, as the core needs it; its
    // counters never count as the code under test's, told by its module (`Mangled.proptastics`).
    .target(
      name: "ProptasticSync",
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // Building the models: TLC run on the modules `Followed` writes, and Lake. Foundation only,
    // never Testing or XCTest, so an executable that runs it runs anywhere.
    .target(
      name: "ProptasticModels",
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // Identifiers with a check, drawn on the core's source.
    .target(
      name: "ProptasticIdentifiers",
      dependencies: ["Proptastic"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // Spreadsheet serial dates, drawn on the core's dates.
    .target(
      name: "ProptasticSerials",
      dependencies: ["Proptastic"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // Path text, drawn on the core's source, with no dependency of its own.
    .target(
      name: "ProptasticPaths",
      dependencies: ["Proptastic"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // IP addresses, host names, emails and URLs, drawn on the core's domains.
    .target(
      name: "ProptasticInternet",
      dependencies: ["Proptastic"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The callbacks the compiler's sanitizer coverage calls, for the coverage-guided search: C,
    // proptastic's only unsafe code, and never instrumented, as `-Xswiftc` doesn't reach it.
    .target(
      name: "ProptasticProbes",
      cSettings: [.enableWarning("all"), .enableWarning("extra"), .treatAllWarnings(as: .error)]
    ),
    // The one function run as the library loads, before any test starts: it registers the
    // observer that tells proptastic which XCTest case is running (S9), as a property's first
    // check comes after its test has started.
    .target(
      name: "ProptasticLoad",
      cSettings: [.enableWarning("all"), .enableWarning("extra"), .treatAllWarnings(as: .error)]
    ),
    // What the macros expand to, run by the compiler.
    .macro(
      name: "ProptasticMacrosPlugin",
      dependencies: [
        .product(name: "SwiftSyntax", package: "swift-syntax"),
        .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
        .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
        .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
        .product(name: "SwiftDiagnostics", package: "swift-syntax"),
      ],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The macros' declarations, which a test file imports.
    .target(
      name: "ProptasticMacros",
      dependencies: ["Proptastic", "ProptasticMacrosPlugin"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The unit tier: no child process, no network, no sleep, writes only under a temporary
    // directory (the test tiers card).
    .testTarget(
      name: "ProptasticTests",
      dependencies: [
        "Proptastic", "ProptasticIdentifiers", "ProptasticSerials", "ProptasticPaths",
        "ProptasticInternet", "ProptasticSync", "ProptasticModels",
      ],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The integration tier: tests that start the test binary again, as a crash's replay does
    // (S10). Each starts few, each cheap, as mutastic runs a test against every mutant it reaches.
    .testTarget(
      name: "IntegrationTests",
      dependencies: ["Proptastic", "ProptasticSync", "ProptasticModels"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The probes in a build with sanitizer coverage, as `just probes` builds it: its tests are
    // there only then, checking its own code's counters and comparisons are told apart.
    .testTarget(
      name: "InstrumentedTests",
      dependencies: ["Proptastic"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The macros: what each expands to, and the types it's used on drawn.
    .testTarget(
      name: "ProptasticMacrosTests",
      dependencies: [
        "ProptasticMacros",
        "ProptasticMacrosPlugin",
        .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
        .product(name: "SwiftDiagnostics", package: "swift-syntax"),
        .product(name: "SwiftSyntaxMacrosGenericTestSupport", package: "swift-syntax"),
      ],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The contract this edition keeps, read from the pinned copy in contract/.
    .testTarget(
      name: "ContractTests",
      dependencies: [
        "Proptastic", "ProptasticIdentifiers", "ProptasticSerials", "ProptasticPaths",
        "ProptasticInternet",
      ],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
  ].filter { target in !instrumented || !macros.contains(target.name) }
)
