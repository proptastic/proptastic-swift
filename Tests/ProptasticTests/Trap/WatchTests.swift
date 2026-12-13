import Foundation
import Testing

@testable import Proptastic

#if canImport(Glibc)
  import Glibc
#elseif canImport(Darwin)
  import Darwin
#endif

@Suite struct WatchTests {
  @Test func eachTryIsWrittenOverTheLastAndArmedOnlyWhileItRuns() throws {
    let file = scratch().appendingPathComponent("running/test.txt")
    let watch = try #require(Watch(file: file, at: "A.swift:1", message: "crashed\n"))
    var during: [String?] = []
    var armed: [UnsafeMutableRawPointer?] = []
    watch.around(.choices(try choices("1/9 0/1 3/9"))) {}
    watch.around(.example(2)) {
      during.append(contents(file))
      armed.append(pthread_getspecific(Signals.slot))
    }
    #expect(during == ["at=A.swift:1\nexample=2\n"])
    #expect(armed.only.flatMap { $0 } != nil)
    #expect(pthread_getspecific(Signals.slot) == nil)
    #expect(contents(file) == "at=A.swift:1\nexample=2\n")
  }

  @Test func whatTheHandlerReadsSaysTheMessageAndWhereCrashedGoes() throws {
    let file = scratch().appendingPathComponent("test.txt")
    let watch = try #require(Watch(file: file, at: "A.swift:1", message: "proptastic: it\n"))
    var armed: Armed?
    watch.around(.example(12)) {
      armed = pthread_getspecific(Signals.slot)?.assumingMemoryBound(to: Armed.self).pointee
    }
    let read = try #require(armed)
    let said = String(
      bytes: UnsafeBufferPointer(start: read.message, count: read.count), encoding: .utf8)
    #expect(said == "proptastic: it\n")
    #expect(read.end == "at=A.swift:1\nexample=12\n".utf8.count)
    let marked = pwrite(read.file, Running.crashedLine, Running.crashedLine.utf8.count, read.end)
    #expect(marked == Running.crashedLine.utf8.count)
    #expect(contents(file) == "at=A.swift:1\nexample=12\ncrashed\n")
  }

  @Test func aFinishedRunsFileGoes() throws {
    let file = scratch().appendingPathComponent("running/test.txt")
    let watch = try #require(Watch(file: file, at: "A.swift:1", message: ""))
    #expect(FileManager.default.fileExists(atPath: file.path))
    watch.finish()
    #expect(!FileManager.default.fileExists(atPath: file.path))
  }

  @Test func aFileThatCantBeOpenedIsNoWatch() throws {
    let folder = scratch()
    try written("a file, not a folder", to: folder.appendingPathComponent("running"))
    #expect(
      Watch(file: folder.appendingPathComponent("running/test.txt"), at: "", message: "") == nil)
  }

  @Test(arguments: [
    (Int32(0), false), (-6, false), (1, true), (0x80, true), (0xFFFF, true), (0x10000, false),
    (0x10001, false),
  ])
  func aFaultsCodeIsFrom1AndASignalSentsIsNot(code: Int32, fault: Bool) {
    var info = siginfo_t()
    info.si_code = code
    #expect(Signals.isFault(&info) == fault)
    #expect(!Signals.isFault(nil))
  }

  @Test func theHandlerIsInstalledForEachTrapsSignalOnce() {
    _ = Signals.installed
    for signal in Signals.caught {
      var action = sigaction()
      sigaction(signal, nil, &action)
      #expect(action.sa_flags & SA_SIGINFO != 0)
      #expect(action.sa_flags & SA_ONSTACK != 0)
    }
  }
}
