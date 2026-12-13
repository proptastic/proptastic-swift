import Foundation

/// The folders the files go in, and the package's `.proptastic/` among them, where the corpus
/// goes. The first time proptastic makes `.proptastic/`, it writes a `.gitignore` there leaving
/// out `fuzz/` and `corpus/`, both caches, so neither is committed by accident; the proposals stay
/// where git sees them. A `.gitignore` already there is never touched, and a folder that exists
/// gets none: a person who deleted it meant to (decisions 97 and 175). Every edition writes the
/// same file, byte for byte, the contract's `gitignore` store's text.
enum Folder {
  /// The project's folder's name.
  static let name = ".proptastic"

  /// What the `.gitignore` says.
  static let gitignore = """
    # Written by proptastic when it made this folder. It's yours: edit or delete it.
    # fuzz/ holds the inputs a search kept to start the next one from: a cache.
    # corpus/ is a cache too, so it isn't committed: machines each grow their own.
    # Remove its line to commit it. proposals.yaml is meant to be seen by git.
    fuzz/
    corpus/

    """

  /// Makes `folder` and the folders above it; when one of them is a `.proptastic` folder this
  /// makes, it gets the `.gitignore`.
  static func make(_ folder: URL) throws(FileError) {
    let home = Self.home(of: folder).flatMap { isFolder($0) ? nil : $0 }
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    } catch {
      throw FileError(folder, "can't be made")
    }
    if let home {
      ignoreCaches(in: home)
    }
  }

  /// `folder`, or the nearest folder above it, named `.proptastic`.
  static func home(of folder: URL) -> URL? {
    var at = folder.standardizedFileURL
    while at.path != "/" {
      if at.lastPathComponent == name { return at }
      at.deleteLastPathComponent()
    }
    return nil
  }

  /// Whether `path` is a folder.
  static func isFolder(_ path: URL) -> Bool {
    var folder: ObjCBool = false
    return FileManager.default.fileExists(atPath: path.path, isDirectory: &folder)
      && folder.boolValue
  }

  /// Writes the `.gitignore` in `home`, unless one is there, as another process's may be: made
  /// only if absent, so two processes making the folder at once write it once. One that can't be
  /// written never stops a property.
  static func ignoreCaches(in home: URL) {
    let file = home.appendingPathComponent(".gitignore")
    try? Data(gitignore.utf8).write(to: file, options: .withoutOverwriting)
  }
}
