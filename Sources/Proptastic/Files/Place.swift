import Foundation

/// Where a property's files go (the `files` binding, E4): proptastic's directory, for the manifest,
/// the events and the counterexamples, and the corpus's folder. Both are found from the package's
/// root, the nearest folder above the `#filePath` of `forAll(…)`'s call that holds a
/// `Package.swift`, never from the process's directory: `xcodebuild` runs a test elsewhere, and
/// on a simulator in its sandbox.
struct Place: Equatable {
  /// proptastic's directory: `PROPTASTIC_DIR`, else `.build/proptastic` in the package's root.
  var dir: URL
  /// The corpus's folder: `PROPTASTIC_CORPUS`, else `.proptastic/corpus` in the package's root;
  /// nil when `PROPTASTIC_CORPUS=off`.
  var corpus: URL?
  /// The fuzz-only area, where a coverage-guided search keeps its inputs: `.proptastic/fuzz` in
  /// the package's root (decision 56).
  var fuzz: URL

  /// Where the files of a property whose `forAll(…)` is in the source file `filePath` go, under
  /// `settings`. A setting's relative path is taken from the package's root. With no
  /// `Package.swift` above the file, as when the source isn't on this machine, the package's root
  /// is the system's temporary folder's `proptastic`, so the files still have a place.
  init(of filePath: String, under settings: Settings) {
    let root =
      Self.package(above: URL(fileURLWithPath: filePath))
      ?? FileManager.default.temporaryDirectory.appendingPathComponent("proptastic")
    let path = { (said: String) in URL(fileURLWithPath: said, relativeTo: root).standardizedFileURL
    }
    dir = settings.dir.map(path) ?? root.appendingPathComponent(".build/proptastic")
    fuzz = root.appendingPathComponent(FuzzArea.path)
    if settings.corpus?.lowercased() == "off" {
      corpus = nil
    } else {
      corpus = settings.corpus.map(path) ?? root.appendingPathComponent(".proptastic/corpus")
    }
  }

  /// The nearest folder above `file` that holds a `Package.swift`; nil when none does.
  static func package(above file: URL) -> URL? {
    var folder = file.standardizedFileURL.deletingLastPathComponent()
    while !FileManager.default.fileExists(
      atPath: folder.appendingPathComponent("Package.swift").path)
    {
      guard folder.path != "/" else { return nil }
      folder.deleteLastPathComponent()
    }
    return folder
  }
}
