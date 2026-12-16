// The coverage-guided fuzzing page: the header reader's properties, which pass at random, and a
// domain that builds headers whole, which finds the bug in a plain run.
import Foundation
import Fuzzing
import Proptastic
import Testing

@Suite struct FuzzingTests {
  // snippet: fuzzing-property
  @Test func anyBytesReadAsAHeaderOrNone() async {
    await forAll(bytes().ofSize(6...12)).check { bytes in
      _ = HeaderReader.read(bytes)
    }
  }
  // end snippet

  @Test func anyBytesSizeABlockSignedOrNone() async {
    await forAll(bytes().ofSize(6...12)).check { bytes in
      _ = HeaderReader.blockSizeSigned(bytes)
    }
  }

  @Test func anyBytesSizeABlockWholeOrNone() async {
    await forAll(bytes().ofSize(6...12)).check { bytes in
      _ = HeaderReader.blockSizeWhole(bytes)
    }
  }
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct HeadersTests {
  // snippet: fuzzing-headers
  @Test func anyHeaderReadsOrNone() async {
    await forAll(headers()).check { header in
      _ = HeaderReader.read(header)
    }
  }

  /// Headers built whole: the magic bytes, then any count and size.
  func headers() -> some Domain<[UInt8]> {
    bytes().ofSize(2).map { [0xCA, 0xFE, 0xBA, 0xBE] + $0 }
  }
  // end snippet
}

let failingOnPurpose = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
