import Proptastic
import Testing

/// The graphs in models/tla are the ones TLC dumps from their specs.
@Test func theModelsGraphsAreCurrent() throws {
  try Models.check()
}
