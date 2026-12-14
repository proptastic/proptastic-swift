import Foundation

/// TLA+'s words, as a config and a module's declarations are read.
package enum Words {
  /// Each word of `text`, a letter or `_` then letters, digits and `_`.
  package static func words(_ text: Substring) -> [String] {
    spans(text).map { span in String(text[span]) }
  }

  /// Where each word of `text` is.
  package static func spans(_ text: Substring) -> [Range<Substring.Index>] {
    var out: [Range<Substring.Index>] = []
    var rest = text
    while let from = rest.firstIndex(where: inWord) {
      let end = rest[from...].firstIndex { character in !inWord(character) } ?? rest.endIndex
      if !rest[from].isNumber { out.append(from..<end) }
      rest = rest[end...]
    }
    return out
  }

  /// Whether `character` is a letter, a digit or `_`, as a TLA+ name's are.
  package static func inWord(_ character: Character) -> Bool {
    character.isLetter || character.isNumber || character == "_"
  }
}

/// The package a file is in.
package enum PackageRoot {
  /// The nearest folder above `file` that holds a `Package.swift`; nil when none does.
  package static func above(_ file: URL) -> URL? {
    var folder = file.standardizedFileURL.deletingLastPathComponent()
    while !FileManager.default.fileExists(
      atPath: folder.appendingPathComponent("Package.swift").path)
    {
      guard folder.path != "/" else { return nil }
      folder.deleteLastPathComponent()
    }
    return folder
  }

  /// `path` taken from the folder `root` when it's relative; as it is when it starts with `/`.
  package static func path(_ path: String, from root: URL) -> URL {
    path.hasPrefix("/") ? URL(fileURLWithPath: path) : root.appendingPathComponent(path)
  }
}

/// The programs on a `PATH`.
package enum Executables {
  /// The first executable file `name` on `environment`'s `PATH`; nil when there's none.
  package static func onPath(_ name: String, _ environment: [String: String]) -> URL? {
    let places = (environment["PATH"] ?? "").split(separator: ":").map { place in
      URL(fileURLWithPath: String(place)).appendingPathComponent(name)
    }
    return places.first { file in FileManager.default.isExecutableFile(atPath: file.path) }
  }
}

/// The two settings building the models reads, by their variables, the same as the library's
/// `Setting.models` and `Setting.tlc` (decision 36, E18): a blank one counts as not set.
package enum ModelSettings {
  /// `PROPTASTIC_MODELS`: where the models are.
  package static let models = "PROPTASTIC_MODELS"
  /// `PROPTASTIC_TLC`: TLC's `tla2tools.jar`.
  package static let tlc = "PROPTASTIC_TLC"

  /// The setting `variable` in `environment`, its whitespace trimmed; nil when it's blank.
  static func given(_ variable: String, in environment: [String: String]) -> String? {
    let said = environment[variable]?.trimmingCharacters(in: .whitespacesAndNewlines)
    return said?.isEmpty == false ? said : nil
  }
}
