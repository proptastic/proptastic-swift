// `swift run Models`, before `swift test`: each spec's graph written beside it in models/tla, and
// the Lean models in models/lean built. What went wrong is said on standard error, and the run
// exits with 1.
// snippet: models-main
import Foundation
import ProptasticModels

do {
  try Models.build()
} catch {
  FileHandle.standardError.write(Data("\(error)\n".utf8))
  exit(1)
}
// end snippet
