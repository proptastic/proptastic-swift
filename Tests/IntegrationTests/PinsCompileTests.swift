import Foundation
import Testing

@testable import Proptastic

/// A value as a program built from its pin prints it, its type and then itself: `UInt64
/// 4294967295`, so a pin of the wrong type or number reads otherwise.
private func printed(_ value: Any) -> String {
  "\(type(of: value)) \(value)"
}

/// Each number of `type` 101 or fewer from its bounds, and 2 or fewer from each power of two from
/// 2^16 it holds, both signs where it has them: every number decision 188 names or writes in hex,
/// and the first either side of each that it doesn't.
private func numbers<Whole: FixedWidthInteger>(_ type: Whole.Type) -> [Any] {
  let nearBounds = (0...101).flatMap { offset in
    [Whole.max - Whole(offset), Whole.min + Whole(offset)]
  }
  let widest = Whole.bitWidth - (Whole.isSigned ? 1 : 0)
  let powers = stride(from: 16, to: widest, by: 1).flatMap { exponent in
    (0...4).map { step in (Whole(1) << exponent) - 2 + Whole(step) }
  }
  let negatives = Whole.isSigned ? powers.map { power in 0 - power } : []
  return nearBounds + powers + negatives
}

/// Every fixed-width whole number type's numbers, and a few held in an array and a tuple.
private func drawnValues() -> [Any] {
  let types: [[Any]] = [
    numbers(Int.self), numbers(Int8.self), numbers(Int16.self), numbers(Int32.self),
    numbers(Int64.self), numbers(Int128.self), numbers(UInt.self), numbers(UInt8.self),
    numbers(UInt16.self), numbers(UInt32.self), numbers(UInt64.self), numbers(UInt128.self),
  ]
  let held: [Any] = [
    [UInt64.max, UInt64(1) << 32, 7], (Int32.min + 1, Int64(1) << 31, -(1 << 40) - 1),
  ]
  return types.flatMap { numbers in numbers } + held
}

/// The numbers of `type` either side of where its literals change: its zeros, its least subnormal
/// and normal, one, its greatest, and its specials, both signs of each.
private func numbers<Real: BinaryFloatingPoint>(_ type: Real.Type) -> [Any] {
  let edges: [Real] = [
    0, .leastNonzeroMagnitude, .leastNonzeroMagnitude.nextUp, .leastNormalMagnitude / 2,
    .leastNormalMagnitude.nextDown, .leastNormalMagnitude, .leastNormalMagnitude.nextUp,
    Real(1).nextDown, 1, Real(1).nextUp, .greatestFiniteMagnitude, .infinity,
  ]
  return edges.flatMap { edge in [edge, -edge] } + [Real.nan]
}

/// A Swift program printing each of `pins` as ``printed(_:)`` does, a function to each thousand
/// so none is too long to compile quickly.
private func program(_ pins: [String]) -> String {
  let parts = stride(from: 0, to: pins.count, by: 1_000).map { start in
    pins[start..<min(start + 1_000, pins.count)]
  }
  let functions = parts.enumerated().map { index, part in
    "@available(macOS 15, iOS 18, *)\nfunc part\(index)() {\n"
      + part.map { pin in "  check(\(pin))\n" }.joined() + "}\n"
  }
  let calls = parts.indices.map { index in "  part\(index)()\n" }.joined()
  return "func check<Value>(_ value: Value) { print(\"\\(type(of: value)) \\(value)\") }\n"
    + functions.joined() + "if #available(macOS 15, iOS 18, *) {\n" + calls + "}\n"
}

/// What `arguments` print, run under `env`, with what they said to stderr after it.
private func run(_ arguments: [String]) throws -> (status: Int32, said: String) {
  let process = Process()
  process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
  process.arguments = arguments
  let output = Pipe()
  process.standardOutput = output
  process.standardError = output
  try process.run()
  let said = output.fileHandleForReading.readDataToEndOfFile()
  process.waitUntilExit()
  return (process.terminationStatus, String(bytes: said, encoding: .utf8) ?? "")
}

/// Compiles the pin of each of `values` with `swiftc`, warnings as errors, and runs it: each must
/// print the value that was drawn, its type and number both, so a pin naming the wrong bound, cast
/// to the wrong type or missing a cast fails, as does one swiftc warns about.
private func expectPinsBuild(_ values: [Any]) throws {
  let pins = try values.map { value in try #require(Writer().source(value)?.flat) }
  let folder = scratch()
  let source = folder.appendingPathComponent("pins.swift")
  try Data(program(pins).utf8).write(to: source)
  let binary = folder.appendingPathComponent("pins").path
  let compiled = try run([
    "swiftc", "-swift-version", "6", "-warnings-as-errors", source.path, "-o", binary,
  ])
  try #require(compiled.status == 0, "\(compiled.said.prefix(2_000))")
  let ran = try run([binary])
  let lines = ran.said.split(separator: "\n").map(String.init)
  #expect(lines.count == values.count)
  for (value, (pin, line)) in zip(values, zip(pins, lines)) where printed(value) != line {
    Issue.record("\(pin) printed \(line), not \(printed(value))")
  }
}

/// Every pin line a number can be written in builds that number again, without a warning.
@Suite struct PinsCompileTests {
  @Test func everyPinOfAWholeNumberCompilesToTheNumberDrawn() throws {
    try expectPinsBuild(drawnValues())
  }

  @Test func everyPinOfAFloatingPointNumberCompilesToTheNumberDrawn() throws {
    let values = numbers(Double.self) + numbers(Float.self)
    try expectPinsBuild(values)
  }

  @Test func theCounterexampleLineShowsThePinLessItsCast() {
    for value in drawnValues() {
      let pin = Writer().source(value)?.flat ?? ""
      let uncast = pin.replacingOccurrences(
        of: #" as U?Int\d*"#, with: "", options: .regularExpression)
      #expect(shown(value).flat == uncast, "\(pin)")
    }
  }
}
