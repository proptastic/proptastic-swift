# ``ProptasticModels``

Build the models your stateful tests follow, before the tests run.

## Overview

A stateful test follows a TLA+ spec by the state graph TLC dumps from it, and a Lean model by the
program Lake builds. SwiftPM has no task that runs before the tests, so an executable of your
package's own builds them: a target named `Models` that depends on this product, which links
neither Testing nor XCTest, so it starts on macOS as anywhere. Run it with `swift run Models`,
before `swift test`:

<!-- snippet: models-main -->
```swift
import Foundation
import ProptasticModels

do {
  try Models.build()
} catch {
  FileHandle.standardError.write(Data("\(error)\n".utf8))
  exit(1)
}
```

A test then holds each graph to its spec with ``Models/check(filePath:)``, so a spec and the graph
its tests follow can't drift apart.

## Topics

### Building the models

- ``Models``
