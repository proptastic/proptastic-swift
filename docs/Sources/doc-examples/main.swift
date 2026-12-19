// Writes the tests a module's examples become: `doc-examples <module> <output> <folder>
// <file>…`, each file one of the module's in its folder. The build tool plugin runs it on every
// build; what's wrong with a doc comment's listing is said as a compiler's error at its line, and
// fails the build.
import DocExamples
import Foundation

/// The file of tests the arguments ask for.
func written(_ arguments: [String]) throws -> (text: String, output: String) {
  guard arguments.count >= 3 else {
    throw Usage()
  }
  let (module, output, folder) = (arguments[0], arguments[1], arguments[2])
  let sources = try arguments.dropFirst(3).map { path in
    SourceFile(
      path: path, name: String(path.dropFirst(folder.count).drop { $0 == "/" }),
      text: try String(contentsOfFile: path, encoding: .utf8))
  }
  return (try Generated.file(module: module, sources: sources), output)
}

/// How the tool is run, said when it isn't run so.
struct Usage: Error, CustomStringConvertible {
  var description: String { "usage: doc-examples <module> <output> <folder> <file>…" }
}

do {
  let (text, output) = try written(Array(CommandLine.arguments.dropFirst()))
  try text.write(toFile: output, atomically: true, encoding: .utf8)
} catch {
  FileHandle.standardError.write(Data("\(error)\n".utf8))
  exit(1)
}
