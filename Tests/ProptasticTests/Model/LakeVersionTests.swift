import Foundation
import Testing

@testable import Proptastic

@Suite struct LakeVersionTests {
  @Test func aLakefileTOMLsPackageVersionComesBeforeItsFirstTable() {
    #expect(LakeVersion.fromTOML("name = \"desk\"\nversion = \"0.1.0\"\n") == "0.1.0")
    #expect(LakeVersion.fromTOML("version=\"2\" # the package's\n") == "2")
    #expect(LakeVersion.fromTOML("version = 1\nversion = \"3\"\n") == "3")
    #expect(LakeVersion.fromTOML("name = \"desk\"\n[[lean_lib]]\nversion = \"0.1.0\"\n") == nil)
    #expect(LakeVersion.fromTOML("versioned = \"1\"\n") == nil)
    #expect(LakeVersion.fromTOML("version = \"\"\n") == nil)
    #expect(LakeVersion.fromTOML("version = 1\n") == nil)
    #expect(LakeVersion.fromTOML("  version = \"1\"\n") == nil)
    #expect(LakeVersion.fromTOML("version = \"1\n") == nil)
  }

  @Test func aLakefileLeansVersionIsAVLiteral() {
    #expect(LakeVersion.fromLean("package desk where\n  version := v!\"0.2.0\"\n") == "0.2.0")
    #expect(LakeVersion.fromLean("version:=v!\"3\"") == "3")
    #expect(LakeVersion.fromLean("myversion := v!\"1\"") == nil)
    #expect(LakeVersion.fromLean("my_version := v!\"1\"") == nil)
    #expect(LakeVersion.fromLean("2version := v!\"1\"") == nil)
    #expect(LakeVersion.fromLean("-- version\nversion := v!\"4\"") == "4")
    #expect(LakeVersion.fromLean("version := \"1\"") == nil)
    #expect(LakeVersion.fromLean("version = v!\"1\"") == nil)
    #expect(LakeVersion.fromLean("version := xx\"1\"") == nil)
  }

  @Test func aLakeProjectWithoutAPackageVersionIsVersionedByItsSources() throws {
    let project = scratch()
    let write = { (path: String, text: String) in
      try written(text, to: project.appendingPathComponent(path))
    }
    try write("lakefile.lean", "package desk where\n")
    try write("Desk.lean", "def fits := true\n")
    try write("Desk/Rule.lean", "theorem t : True := trivial\n")
    try write("Desk/.lake/Old.lean", "ignored")
    try write(".lake/build/Out.lean", "ignored")
    try write("README.md", "ignored")
    let first = try #require(LakeVersion.of(project))
    #expect(first.hasPrefix("sha256:") && first.count == "sha256:".count + 8)
    try write("README.md", "still ignored")
    try write(".lake/build/Out.lean", "still ignored")
    try write("Desk/.lake/Old.lean", "still ignored")
    #expect(LakeVersion.of(project) == first)
    try write("lean-toolchain", "leanprover/lean4:v4.20.0\n")
    let toolchain = try #require(LakeVersion.of(project))
    #expect(toolchain != first)
    try write("lake-manifest.json", "{}")
    let manifest = try #require(LakeVersion.of(project))
    #expect(manifest != toolchain)
    try write("Desk/Rule.lean", "theorem u : True := trivial\n")
    #expect(LakeVersion.of(project) != manifest)
  }

  @Test func aLakeProjectsTOMLWinsOverItsLeanLakefile() throws {
    let project = scratch()
    let toml = project.appendingPathComponent("lakefile.toml")
    try written("version = \"1\"\n", to: toml)
    try written("version := v!\"2\"\n", to: project.appendingPathComponent("lakefile.lean"))
    #expect(LakeVersion.of(project) == "1")
    try FileManager.default.removeItem(at: toml)
    #expect(LakeVersion.of(project) == "2")
    try written("name = \"desk\"\n", to: toml)
    #expect(LakeVersion.of(project) == LakeVersion.hash(project))
    #expect(LakeVersion.of(scratch()) == nil)
  }

  @Test func aHashIsOfEachFilesPathAndBytesInPathOrder() throws {
    let project = scratch()
    let later = project.appendingPathComponent("b.lean")
    let earlier = project.appendingPathComponent("A/a.lean")
    try written("b", to: later)
    try written("a", to: earlier)
    // SHA-256 of "A/a.leanab.leanb": each path from the project, with `/`, then its bytes.
    #expect(LakeVersion.hash(project, [later, earlier]) == "sha256:5e609dc4")
    #expect(LakeVersion.hash(project, [earlier, later]) == "sha256:5e609dc4")
  }

  @Test func aProgramIsAPathFromTheRootOrTheFirstOnThePath() throws {
    let root = scratch()
    let bin = root.appendingPathComponent("bin")
    let program = bin.appendingPathComponent("desk")
    try written("#!/bin/sh\n", to: program)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
    try written("", to: root.appendingPathComponent("plain/desk"))
    #expect(try Model.found("bin/desk", in: root).path == program.standardizedFileURL.path)
    #expect(try Model.found(program.path, in: scratch()).path == program.standardizedFileURL.path)
    let path = root.appendingPathComponent("plain").path + "::" + bin.path
    #expect(try Model.found("desk", in: root, environment: ["PATH": path]).path == program.path)
    #expect(throws: ModelFailure(description: "no such program")) {
      try Model.found("plain/desk", in: root)
    }
    #expect(throws: ModelFailure(description: "no desk on the PATH")) {
      try Model.found("desk", in: root, environment: [:])
    }
  }

  @Test func theModelsDirectoryIsASetting() throws {
    #expect(try Settings(environment: ["PROPTASTIC_MODELS": "specs"]).models == "specs")
    #expect(try Settings(environment: [:]).models == nil)
  }
}
