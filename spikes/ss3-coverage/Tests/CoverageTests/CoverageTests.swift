import Foundation
import Lib
import Probes
import Testing

@Test func counters() {
  var names = [CChar](repeating: 0, count: 4096)
  let unnamed = probes_by_module(&names, names.count)
  print("SS3 modules=\(probes_modules()) counters=\(probes_counters()) by module: \(String(cString: names)) unnamed=\(unnamed)")
  let inputs: [[UInt8]] = [[1], [1, 2, 3, 4], [0xCA, 0xFE, 0xBA, 0xBE], [0xCA, 0xFE, 0xBA, 0xBE, 0, 0, 0], [250, 0, 0, 0]]
  for input in inputs {
    probes_reset()
    let result = parse(input)
    let reached = probes_reached_in("Lib")
    let sawMagic = probes_saw_const(0xCAFE_BABE) != 0
    print("SS3 parse(\(input)) = \(result): Lib reached=\(reached) saw 0xCAFEBABE=\(sawMagic)")
    if input.count >= 4 { probes_reset(); _ = parse(input); probes_dump("Lib") }
  }
}

@Test func overhead() {
  let start = Date()
  var total = 0
  for _ in 0..<20 { total &+= busy(5_000_000) }
  print("SS3 busy seconds=\(String(format: "%.3f", Date().timeIntervalSince(start))) total=\(total)")
}
