// swift-tools-version: 6.2
// proptastic's Swift edition: property-based testing that reads the same in every language.
// Swift 6.2 is the oldest toolchain it builds with (Brian, 12 Dec 2026), and macOS 15 and iOS 18
// the oldest systems, for `Int128` and the task executors steps on threads run on.
import PackageDescription

let package = Package(
  name: "proptastic",
  platforms: [.macOS(.v15), .iOS(.v18)],
  products: [
    .library(name: "Proptastic", targets: ["Proptastic"])
  ],
  targets: [
    .target(
      name: "Proptastic",
      dependencies: ["ProptasticProbes"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The callbacks the compiler's sanitizer coverage calls, for the coverage-guided search: C,
    // proptastic's only unsafe code, and never instrumented, as `-Xswiftc` doesn't reach it.
    .target(
      name: "ProptasticProbes",
      cSettings: [.enableWarning("all"), .enableWarning("extra"), .treatAllWarnings(as: .error)]
    ),
    // The unit tier: no child process, no network, no sleep, writes only under a temporary
    // directory (the test tiers card).
    .testTarget(
      name: "ProptasticTests",
      dependencies: ["Proptastic"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The probes in a build with sanitizer coverage, as `just probes` builds it: its tests are
    // there only then, checking its own code's counters and comparisons are told apart.
    .testTarget(
      name: "InstrumentedTests",
      dependencies: ["Proptastic"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The contract this edition keeps, read from the pinned copy in contract/.
    .testTarget(
      name: "ContractTests",
      dependencies: ["Proptastic"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
  ]
)
