// The API reference's examples run: on every build of the target it's applied to, each library
// module of proptastic's has its doc comments' Swift listings written as tests, by
// `doc-examples`, into the build's own folder. They're never committed, so a listing and what
// runs can't drift apart.
import Foundation
import PackagePlugin

@main struct DocExamplesPlugin: BuildToolPlugin {
  func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
    let tool = try context.tool(named: "doc-examples")
    return try Self.modules(of: context.package).map { module in
      let files = module.sourceFiles(withSuffix: "swift").map(\.url)
      let output = context.pluginWorkDirectoryURL.appending(path: "\(module.name)Examples.swift")
      return .buildCommand(
        displayName: "Writing the examples of \(module.name)'s doc comments",
        executable: tool.url,
        arguments: [module.name, output.path, module.directoryURL.path] + files.map(\.path),
        inputFiles: files, outputFiles: [output])
    }
  }

  /// The modules of proptastic's library products, which `package` depends on: each once.
  static func modules(of package: Package) throws -> [SourceModuleTarget] {
    let library = package.dependencies.map(\.package).first { dependency in
      dependency.products.contains { $0.name == "Proptastic" }
    }
    guard let library else { throw NoLibrary() }
    var seen = Set<String>()
    return library.products.filter { $0 is LibraryProduct }.flatMap(\.targets)
      .compactMap { $0 as? SourceModuleTarget }
      .filter { seen.insert($0.name).inserted }
  }
}

/// The package the plugin is applied in doesn't depend on proptastic.
struct NoLibrary: Error, CustomStringConvertible {
  var description: String { "the package doesn't depend on proptastic, whose examples these are" }
}
