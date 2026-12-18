- **A package that depends on swift-syntax itself can depend on proptastic too.** proptastic
  required swift-syntax 602.0.0 exactly, for its macros, so SwiftPM refused a package that needed
  another version as well, such as one with macros of its own on 600 or 601. It now takes any
  swift-syntax from 600.0.0 up to, not including, 605.0.0, and CI builds the package and tests the
  macros at both ends of that range, on Swift 6.2, 6.3 and a Mac.
