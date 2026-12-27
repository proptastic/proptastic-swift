// Every state: a stateful test of a small model visits each state once in place of random runs.
import Proptastic
import Testing

// snippet: every-state-crossing
enum Light {
  case red, green, amber
}

/// Two lights at a crossing, each stepping red, green, amber.
struct Crossing {
  var north = Light.red
  var east = Light.red

  var lights: [Light] { [north, east] }
  var oneIsRed: Bool { lights.contains(.red) }

  mutating func changeNorth() { north = next(north, other: east) }

  mutating func changeEast() { east = next(east, other: north) }
}

/// What `light` steps to: green has to wait for the other's red.
func next(_ light: Light, other: Light) -> Light {
  switch light {
  case .red: other == .red ? .green : .red
  case .green: .amber
  case .amber: .red
  }
}
// end snippet

/// The same, but green as soon as the other isn't.
func hasty(_ light: Light, other: Light) -> Light {
  light == .red && other != .green ? .green : next(light, other: other)
}

/// A crossing whose lights are hasty.
struct HastyCrossing {
  var north = Light.red
  var east = Light.red

  var lights: [Light] { [north, east] }
  var oneIsRed: Bool { lights.contains(.red) }

  mutating func changeNorth() { north = hasty(north, other: east) }

  mutating func changeEast() { east = hasty(east, other: north) }
}

@Suite struct EveryStateTests {
  // snippet: every-state-passes
  @Test func oneLightIsAlwaysRed() async {
    await forAll(
      steps { Crossing() }
        .step("north") { crossing in crossing.changeNorth() }
        .step("east") { crossing in crossing.changeEast() }
        .invariant("one light is red") { crossing in crossing.oneIsRed }
    )
    .inEveryState { crossing in crossing.lights }
    .check()
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct EveryStateFailingTests {
  // snippet: every-state-hasty
  @Test func oneHastyLightIsAlwaysRed() async {
    await forAll(
      steps { HastyCrossing() }
        .step("north") { crossing in crossing.changeNorth() }
        .step("east") { crossing in crossing.changeEast() }
        .invariant("one light is red") { crossing in crossing.oneIsRed }
    )
    .inEveryState { crossing in crossing.lights }
    .check()
  }
  // end snippet

  // snippet: every-state-left-out
  @Test func oneLightIsAlwaysRedByTheNorthAlone() async {
    await forAll(
      steps { Crossing() }
        .step("north") { crossing in crossing.changeNorth() }
        .step("east") { crossing in crossing.changeEast() }
        .invariant("one light is red") { crossing in crossing.oneIsRed }
    )
    .inEveryState { crossing in crossing.north }
    .check()
  }
  // end snippet
}
