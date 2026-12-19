#if canImport(Glibc)
  import Glibc
#elseif canImport(Android)
  import Android
#elseif canImport(Darwin)
  import Darwin
#endif

extension Signals {
  /// Whether the signal `info` and `context` describe came from an instruction that faulted,
  /// rather than being sent: see `isFault(code:instruction:)`.
  static func isFault(_ info: UnsafePointer<siginfo_t>?, _ context: UnsafeMutableRawPointer?)
    -> Bool
  {
    isFault(code: info?.pointee.si_code ?? 0, instruction: instruction(at: context))
  }

  /// Whether a signal of `code`, at `instruction` where it's known, came from an instruction that
  /// faulted: a fault's code is from 1, where Linux's for a signal sent are 0 or less and Darwin's
  /// from `0x10001`; but on arm64 Darwin a `brk`, Swift's trap, arrives as `SIGTRAP` with code 0,
  /// as a raised one does, so there the instruction it stopped at tells them apart.
  static func isFault(code: Int32, instruction: UInt32?) -> Bool {
    (1..<0x10000).contains(code) || instruction.map(isBreakpoint) == true
  }

  /// Whether `instruction` is arm64's `brk #imm16`: `0xd4200000` with the immediate in bits 5 to
  /// 20.
  static func isBreakpoint(_ instruction: UInt32) -> Bool {
    instruction & 0xFFE0_001F == 0xD420_0000
  }

  /// Whether a signal is one process `me` sent itself: not a fault, and `sender` is `me`.
  static func sentItself(fault: Bool, sender: pid_t?, me: pid_t) -> Bool {
    !fault && sender == me
  }

  /// The process that sent the signal `info` describes, as its sender's details say it; for a
  /// fault, whatever those bytes hold.
  static func sender(of info: UnsafePointer<siginfo_t>?) -> pid_t? {
    #if canImport(Glibc)
      info?.pointee._sifields._kill.si_pid
    #elseif canImport(Android)
      info?.pointee._sifields._kill._pid
    #else
      info?.pointee.si_pid
    #endif
  }

  #if canImport(Darwin) && arch(arm64)
    /// The instruction the thread stopped at, from `context`'s program counter: only Darwin's
    /// `brk` needs it read.
    static func instruction(at context: UnsafeMutableRawPointer?) -> UInt32? {
      guard let context else { return nil }
      let machine: UnsafeMutablePointer<__darwin_mcontext64>? =
        context.assumingMemoryBound(to: ucontext_t.self).pointee.uc_mcontext
      guard let machine else { return nil }
      return UnsafePointer<UInt32>(bitPattern: UInt(machine.pointee.__ss.__pc))?.pointee
    }
  #else
    /// None: elsewhere a fault's code says it's one.
    static func instruction(at context: UnsafeMutableRawPointer?) -> UInt32? { nil }
  #endif
}
