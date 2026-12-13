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
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The unit tier: no child process, no network, no sleep, writes only under a temporary
    // directory (the test tiers card).
    .testTarget(
      name: "ProptasticTests",
      dependencies: ["Proptastic"],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // The integration tier: tests that start the test binary again, as a crash's replay does
    // (S10). Each starts few, each cheap, as mutastic runs a test against every mutant it reaches.
    .testTarget(
      name: "IntegrationTests",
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
