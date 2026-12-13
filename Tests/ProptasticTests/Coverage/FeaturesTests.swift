import Testing

@testable import Proptastic

@Suite struct FeaturesTests {
  @Test(
    arguments: [
      (0, nil), (1, 0), (2, 1), (3, 2), (4, 3), (7, 3), (8, 4), (15, 4), (16, 5), (31, 5), (32, 6),
      (127, 6), (128, 7), (255, 7),
    ] as [(UInt8, Int?)])
  func aCountFallsInItsBucket(count: UInt8, bucket: Int?) {
    #expect(Features.bucket(count) == bucket)
  }

  @Test func anInputAddsTheFeaturesNoneBeforeItReached() {
    var features = Features()
    #expect(features.add([1, 0, 2]) == 2)
    #expect(features.count == 2 && features.edges == 2)
    #expect(features.add([1, 0, 2]) == 0)
    #expect(features.add([3, 0, 2]) == 1)
    #expect(features.count == 3 && features.edges == 2)
  }

  @Test func moreCountersThanBeforeAreAddedToo() {
    var features = Features()
    #expect(features.add([1]) == 1)
    #expect(features.add([1, 0, 200]) == 1)
    #expect(features.add([]) == 0)
    #expect(features.count == 2 && features.edges == 2)
  }

  @Test func eachBucketOfOneCounterIsAFeature() {
    var features = Features()
    let added = [1, 2, 3, 4, 8, 16, 32, 128, 5, 0].map { features.add([UInt8($0)]) }
    #expect(added == [1, 1, 1, 1, 1, 1, 1, 1, 0, 0])
    #expect(features.count == 8 && features.edges == 1)
  }
}
