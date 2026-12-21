import Foundation
import Testing

@testable import Proptastic

/// The contract this edition keeps (proptastic/proptastic's contract/v1.json), read from the copy
/// pinned in contract/. `scripts/contract-pin-check.sh` checks the copy is the file
/// contract/pin.json names.
@Suite struct ContractTests {
  let contract: [String: Any]

  init() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    let url = root.appendingPathComponent("contract/v1.json")
    let json = try JSON.read(Data(contentsOf: url))
    contract = try #require(json as? [String: Any])
  }

  @Test func swiftIsAnEditionOfTheContract() throws {
    let editions = try #require(contract["editions"] as? [String: Any])
    let swift = try #require(editions["swift"] as? [String: Any])
    #expect(swift["name"] as? String == "Swift")
  }

  @Test func everySettingReadIsOneTheContractNames() throws {
    let settings = try #require(contract["settings"] as? [String: Any])
    let variables = try #require(settings["variables"] as? [[String: Any]])
    let named = Set(variables.compactMap { $0["variable"] as? String })
    for setting in Setting.allCases {
      #expect(named.contains(setting.variable), "\(setting.variable) isn't in the contract")
    }
  }

  /// The Unicode version and categories are the contract's, and each golden code point is
  /// escaped, or not, as the contract says: a lone surrogate, which a Swift string can't hold, by
  /// the table alone.
  @Test func everyGoldenPointIsEscapedAsTheContractSays() throws {
    let escaping = try #require(contract["escaping"] as? [String: Any])
    #expect(escaping["unicode"] as? String == escapingUnicode)
    #expect(escaping["categories"] as? [String] == ["Cc", "Cf", "Cs", "Co", "Cn", "Zl", "Zp"])
    let golden = try #require(escaping["golden"] as? [[String: Any]])
    #expect(golden.count >= 15)
    for entry in golden {
      let point = try #require(UInt32(entry["point"] as? String ?? "", radix: 16))
      let escaped = try #require(entry["escaped"] as? Bool)
      #expect(Escaping.held(point) == escaped, "\(entry)")
      if let scalar = Unicode.Scalar(point) {
        #expect(Escaping.escaped(scalar) == escaped, "\(entry)")
      }
    }
  }

  /// A line feed, a tab and a carriage return take their short escape in a value, a pin line and
  /// an event alike, never the `\\u` form (decision 17).
  @Test func eachShortEscapeIsTheContracts() throws {
    let escaping = try #require(contract["escaping"] as? [String: Any])
    let short = try #require(escaping["short"] as? [[String: Any]])
    #expect(short.count == 3)
    for entry in short {
      let point = try #require(UInt32(entry["point"] as? String ?? "", radix: 16))
      let scalar = try #require(Unicode.Scalar(point))
      let quoted = "\"" + (try #require(entry["escape"] as? String)) + "\""
      #expect(Escaping.quoted(String(scalar)) == quoted, "\(entry)")
      #expect(JSON.quoted(String(scalar)) == quoted, "\(entry)")
    }
  }

  @Test func aSeedIsReadAsTheContractSays() throws {
    let settings = try #require(contract["settings"] as? [String: Any])
    let variables = try #require(settings["variables"] as? [[String: Any]])
    let seed = try #require(variables.first { $0["variable"] as? String == "PROPTASTIC_SEED" })
    #expect(seed["takes"] as? String == "`0x` and up to 16 hex digits")
    #expect(Seed(parsing: "0x" + String(repeating: "f", count: 16)) != nil)
    #expect(Seed(parsing: "0x" + String(repeating: "f", count: 17)) == nil)
  }

  /// Every example of the contract's choices grammar reads as its values and bounds, and writes
  /// as the contract says: its own text, unless it gives what a writer writes instead.
  @Test func choicesAreTheContractsGrammar() throws {
    let counterexamples = try #require(contract["counterexamples"] as? [String: Any])
    let grammar = try #require(counterexamples["choices"] as? [String: Any])
    let examples = try #require(grammar["examples"] as? [[String: Any]])
    #expect(!examples.isEmpty)
    for example in examples {
      let text = try #require(example["text"] as? String)
      let values = try #require(example["values"] as? [String])
      let bounds = try #require(example["bounds"] as? [String])
      let choices = try Choices(parsing: text)
      #expect(choices.choices.map { String($0.value) } == values, "\(text)")
      #expect(choices.choices.map { String($0.bound) } == bounds, "\(text)")
      #expect(choices.description == (example["writes"] as? String ?? text), "\(text)")
    }
  }

  /// The contract's golden entries under `path`, a key at each step.
  func golden(_ path: String...) throws -> [[String: String]] {
    var at: Any = contract
    for key in path {
      at = try #require((at as? [String: Any])?[key])
    }
    let golden = try #require(at as? [[String: String]])
    #expect(!golden.isEmpty)
    return golden
  }

  /// Every golden counterexample id is the one the store saves for its property and choices
  /// (decision 52; the `goldenIds` binding, E23).
  @Test func everyGoldenIDIsTheStoresID() throws {
    for golden in try golden("counterexamples", "ids", "golden") {
      let property = try #require(golden["property"])
      let choices = try Choices(parsing: try #require(golden["choices"]))
      let store = Counterexamples(dir: FileManager.default.temporaryDirectory, property: property)
      #expect(Names.counterexampleID(of: property, choices.text) == golden["id"], "\(property)")
      #expect(store.id(of: choices) == golden["id"], "\(property)")
    }
  }

  /// Every golden name is the one the stores give each file and folder named after a property
  /// (decision 90).
  @Test func everyGoldenNameIsTheStoresName() throws {
    let dir = URL(fileURLWithPath: "/build/proptastic")
    let root = URL(fileURLWithPath: "/package/.proptastic/corpus")
    for golden in try golden("names", "golden") {
      let property = try #require(golden["property"])
      let name = try #require(golden["name"])
      #expect(Names.name(property) == name, "\(property)")
      let counterexample = Counterexample.file(in: dir, of: property)
      #expect(counterexample.path == "/build/proptastic/counterexamples/\(name).txt")
      #expect(Event.file(in: dir, of: property).path == "/build/proptastic/events/\(name).json")
      let corpus = Corpus(root: root, key: property, shape: "")
      #expect(corpus.folder.path == "/package/.proptastic/corpus/\(name)")
    }
  }

  /// Every golden corpus entry's name is the one the corpus gives its choices.
  @Test func everyGoldenCorpusNameIsTheCorpussName() throws {
    for golden in try golden("counterexamples", "corpusNames", "golden") {
      let choices = try Choices(parsing: try #require(golden["choices"]))
      #expect(Names.entry(choices) == golden["name"], "\(choices.text)")
    }
  }

  /// The `.proptastic/.gitignore` is the `gitignore` store's text, byte for byte.
  @Test func theGitignoreIsTheStoresText() throws {
    let stores = try #require(contract["stores"] as? [[String: Any]])
    let gitignore = try #require(stores.first { $0["store"] as? String == "gitignore" })
    #expect(Folder.gitignore == gitignore["text"] as? String)
  }

  /// The files are where the contract's stores say, under the names it gives them.
  @Test func theFilesAreWhereTheStoresSay() throws {
    let stores = try #require(contract["stores"] as? [[String: Any]])
    let path = { (store: String) in
      stores.first { $0["store"] as? String == store }?["path"] as? String ?? ""
    }
    #expect(path("manifest").hasPrefix(Manifest.file + " in the build directory"))
    #expect(path("events").hasPrefix(Event.folder + "/<name>.json in the build directory"))
    #expect(path("counterexamples").hasPrefix(Counterexample.folder + "/<name>.txt"))
    #expect(path("corpus").hasPrefix(Folder.name + "/corpus/<name>/"))
    let manifest = try #require(contract["manifest"] as? [String: Any])
    #expect(manifest["schema"] as? String == Manifest.schema)
    let schemas = try #require(contract["schemas"] as? [String: [String: Any]])
    #expect(schemas["events"]?["id"] as? String == Event.schema)
  }

  /// A manifest's line has the contract's fields, in its order, `displayName` last (decision 180).
  @Test func aManifestLineHasTheContractsFieldsInOrder() throws {
    let manifest = try #require(contract["manifest"] as? [String: Any])
    let fields = try #require(manifest["fields"] as? [[String: Any]])
    var line = ManifestProperty(
      id: "M.S/a()", class: "M.S", method: "a()", signature: "a()", key: "M.S/a()", domains: "D",
      seed: "0x1", seeded: "chain", tries: 1, budget: nil, profile: "local", at: nil)
    line.task = "test"
    guard case .object(let written) = line.json else {
      Issue.record("a manifest's line isn't an object")
      return
    }
    #expect(written.map(\.0) == fields.compactMap { $0["field"] as? String })
  }
}
