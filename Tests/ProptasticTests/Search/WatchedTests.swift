import Foundation
import Synchronization
import Testing

@testable import Proptastic

/// A state with nothing in it.
private final class Untold: Sendable {}

@Suite struct WatchedTests {
  let watched = Search.Watched()

  /// `text`'s choices, as an input a search replays.
  func held(_ text: String) throws -> Search.Held { .choices(try Choices(parsing: text)) }

  /// The choices of the input late by now, on a limit it can't but have passed.
  var late: String? { watched.overdue(.zero)?.text }

  @Test func anInputIsLateOnceItHasRunForTheLimit() throws {
    #expect(late == nil, "nothing runs")
    watched.starts(try held("1/9 2/9"))
    #expect(watched.overdue(.seconds(60)) == nil)
    #expect(late == "1/9 2/9")
  }

  @Test func anInputIsTimedOnlyWhileItRuns() throws {
    watched.starts(try held("1/9"))
    #expect(watched.timed(false))
    #expect(late == nil)
    #expect(!watched.timed(true))
    #expect(late == "1/9")
  }

  @Test func whatHasItsOwnDeadlineIsntTimedNorIsWhatWasntBefore() throws {
    watched.starts(try held("1/9"))
    watched.untimed { #expect(late == nil) }
    #expect(late == "1/9")
    watched.timed(false)
    watched.untimed {}
    #expect(late == nil)
  }

  @Test func aFreshInputIsWhatItHasDrawnSoFar() {
    let noted = Search.Noted()
    watched.starts(.noted(noted))
    #expect(late?.isEmpty == true)
    let source = Source.random(0x5eed)
    source.noted = noted
    _ = lists(integers(UInt8.self)).draw(source)
    #expect(late == source.choices.text)
    #expect(late?.isEmpty == false)
  }

  /// Whether it was kept before, drawn afresh or a kept one changed.
  @Test func theInputItsCheckRunsIsTheOneThatWouldBeNamed() async throws {
    let probes = FakeProbes()
    var plan = plan(probes, seed: 0x5eed, tries: 60)
    plan.watched = watched
    var runs = 0
    let ended = try await searched(plan, from: ["1/1 7/255 0/1"]) { bytes in
      probes.hit(min(bytes.count, 63))
      let named = try #require(watched.overdue(.zero))
      #expect(Source.replay(named).draw(lists(integers(UInt8.self))) == bytes)
      runs += 1
      if runs == 60 { throw Planted(description: "the last") }
    }
    #expect(runs == 60 && ended.failed != nil)
    #expect(late == nil)
  }

  @Test func aHangIsWrittenAsJavasWorkerWritesIt() throws {
    let package = try Package()
    let choices = try Choices(parsing: "202/255 254/255")
    try FuzzArea.writeHang(choices, in: package.root)
    let file = package.root.appendingPathComponent("fuzz/hang-27e6b597")
    #expect(contents(file) == "202/255 254/255\n")
  }

  /// What the watch would end the process with, the input late in `dir`: its thread then waits for
  /// ever, as nothing may return from the end of a process.
  func ended(in dir: URL) async -> Int32 {
    await withCheckedContinuation { ended in
      watched.watch(in: dir, limit: .milliseconds(50)) { status in
        ended.resume(returning: status)
        while true { Thread.sleep(forTimeInterval: 3600) }
      }
    }
  }

  @Test func theWatchEndsTheProcessOnceALateInputIsWritten() async throws {
    let package = try Package()
    watched.starts(try held("202/255 254/255"))
    #expect(await ended(in: package.root) == 3)
    let file = package.root.appendingPathComponent("fuzz/hang-27e6b597")
    #expect(contents(file) == "202/255 254/255\n")
  }

  /// The search still ends, its last word on stderr, rather than hang for want of a file.
  @Test func aLateInputThatCantBeWrittenEndsTheProcessToo() async throws {
    let package = try Package()
    let file = package.root.appendingPathComponent("not-a-directory")
    try Data().write(to: file)
    watched.starts(try held("1/9"))
    #expect(await ended(in: file) == 3)
  }

  /// Nothing runs on the process's own watch here, so it finds nothing late.
  @Test func anArmedProcessIsWatchedByItsOwnWatch() throws {
    let given = Search.Wiring.process.watched(try Package().root, .seconds(3600))
    #expect(given === Search.Watched.process)
  }

  #if os(macOS) || os(Linux)
    /// A search in a process of its own, its check looping for ever on any list of three or more.
    @Test func anInputThatNeverReturnsEndsTheProcessAndIsNamed() async throws {
      let files = FileManager.default.temporaryDirectory
        .appendingPathComponent("proptastic-hang-\(getppid())-\(getpid())")
      setenv("PROPTASTIC_TEST_HANG", files.path, 1)
      defer {
        unsetenv("PROPTASTIC_TEST_HANG")
        try? FileManager.default.removeItem(at: files)
      }
      await #expect(processExitsWith: .exitCode(3)) {
        let dir = try #require(ProcessInfo.processInfo.environment["PROPTASTIC_TEST_HANG"])
        let watched = Search.Wiring.process.watched(
          URL(fileURLWithPath: dir), .milliseconds(200))
        let probes = FakeProbes()
        var plan = plan(probes, seed: 0x5eed, tries: 100_000)
        plan.watched = watched
        _ = try await searched(plan) { bytes in
          while bytes.count >= 3 { Thread.sleep(forTimeInterval: 0.005) }
        }
      }
      let written = try FileManager.default.contentsOfDirectory(
        at: files.appendingPathComponent("fuzz"), includingPropertiesForKeys: nil)
      let file = try #require(written.only)
      #expect(file.lastPathComponent.hasPrefix("hang-"))
      let text = try #require(contents(file)?.trimmingCharacters(in: .newlines))
      let drawn = Source.replay(try Choices(parsing: text)).draw(lists(integers(UInt8.self)))
      #expect(drawn.count >= 3)
    }

    /// A schedule has a deadline of its own, on threads as on tasks; in a process of its own, as
    /// the input it runs in is the process's.
    @Test func noStepOfAScheduleIsTimed() async {
      await #expect(processExitsWith: .success) {
        let watched = Search.Watched.process
        watched.starts(.choices(try Choices(parsing: "1/9")))
        let untimed = Mutex(0)
        let look = { @Sendable in
          if watched.overdue(.zero) == nil { untimed.withLock { $0 += 1 } }
        }
        let onThreads = steps { Untold() }.step("look") { _ in look() }
        let run = try onThreads.pinned([thread([step("look")])], on: 1)
        _ = onThreads.scheduled(run, Explorer(bound: 0))
        precondition(untimed.withLock { $0 } == 1)
        precondition(watched.overdue(.zero) != nil)
        let onTasks = steps { Untold() }.step("look") { _ in
          await Task.yield()
          look()
        }
        let awaited = try onTasks.pinned([thread([step("look")])], on: 1)
        _ = onTasks.scheduledOnTasks(awaited, Explorer(bound: 0))
        precondition(untimed.withLock { $0 } == 2)
      }
    }
  #endif
}
