// `swift run Models`, before `swift test`: each spec's graph written beside it, and the Lean models
// built. What went wrong is said on standard error, and the run exits with 1.
import Foundation
import ProptasticModels

do {
  try Models.build()
} catch {
  FileHandle.standardError.write(Data("\(error)\n".utf8))
  exit(1)
}
